# frozen_string_literal: true

require "open3"

module Huayu
  class WordClipBuilder
    KINDS = %i[word character collocation].freeze
    RATE = 22_050
    PAD_BEFORE_MS = 80
    PAD_AFTER_MS = 240
    FADE_MS = 15
    FREE_FADE_MS = 120
    JOINT_FADE_MS = 40
    MIN_SCORE = 80
    CALM_MS = 250..430
    MS_PER_POINT = 5
    JOINT_COST = 12
    CLEAN_DB = 35
    FRAME_MS = 20
    ABRUPT_DB = -6
    ABRUPT_COST = 8
    SONORANTS = /\A[mnlrywaeo]/
    SLOWEST_TEMPO = 0.8
    SANDHI_MARGIN = 5
    RISE_ST = 1.5
    RISE_POINTS = 6
    GRADE_PAD_MS = 400
    CANDIDATES = 60
    HEARD_AT_ONCE = 8
    WEAK_LEVELS = %w[red dark].freeze
    NOT_HAN = /\P{Han}/
    PHRASES = "pronunciation/corpus_cv/manifest.json"
    PHRASE_AUDIO = "pronunciation/corpus_cv/audio"
    LISTENING_AUDIO = "listening/audio"
    SOURCE = "Common Voice zh-TW (CC0-1.0), cut from Taiwan-born speakers' recordings"

    Source = Data.define(:text, :path, :lexeme)
    Cut = Data.define(:word, :sentence, :score, :pace, :clean_db, :joint, :onset_db, :wav, :source) do
      def rank
        hurry = [CALM_MS.min - pace, pace - CALM_MS.max, 0].max / MS_PER_POINT
        noise = [CLEAN_DB - clean_db, 0].max
        score - hurry - noise - (joint ? JOINT_COST : 0) - (onset_db > ABRUPT_DB ? ABRUPT_COST : 0)
      end
    end

    def self.starter_words
      StarterTrack.lessons.flat_map(&:words).map(&:zh).uniq.select { |text|
        text.length > 1 && MoeAudio.for(text, zhuyin: zhuyin_of(text)).nil?
      }
    end

    def self.zhuyin_of(text) = Lexeme.where(kind: KINDS).find_by(text:)&.headline_zhuyin

    def initialize(
      words:,
      release: nil,
      clip: nil,
      out: AppData.media_path("word_clips"),
      log: $stdout,
      backend: Pronunciation::AcousticBackend.new,
      listener: WordListener.new
    )
      @words = words
      @release = release && Pathname(release)
      @clip = clip
      @out = out
      @log = log
      @backend = backend
      @listener = listener
    end

    def call
      clips = existing
      Dir.mktmpdir do |tmp|
        @tmp = tmp
        @words.each do |word|
          cut, made = best_cut(word)
          @log.puts(cut ? "#{word}: #{summary(cut)}" : "#{word}: no clean recording")
          cut ? clips[word] = publish(cut, made) : clips.delete(word)
        end
      end

      write(clips)
      clips.size
    end

    private

    def best_cut(word)
      target = Lexeme.where(kind: KINDS).find_by(text: word)
      rows = target && PronunciationTarget.new(target).syllables
      return nil if rows.blank? || rows.size != word.length

      cuts = sources_for(word).first(CANDIDATES).filter_map { |source| cut_from(source, word, rows) }
      recognized(word, cuts.sort_by { |cut| -cut.rank })
    end

    def recognized(word, cuts)
      cuts.each_slice(HEARD_AT_ONCE) do |slice|
        made = slice.index_by { |cut| render(cut) }
        path = @listener.heard(word, made.keys).first
        return [made[path], path] if path
      end

      nil
    end

    def summary(cut)
      edge = cut.joint ? "inside" : "at the end"
      "#{cut.score}, #{cut.pace} ms a syllable, #{cut.clean_db} dB clean, starts at #{cut.onset_db} dB, #{edge} of #{cut.sentence}"
    end

    def sources_for(word)
      sources
        .select { |source| @clip.nil? || source.path.to_s.include?(@clip) }
        .select { |source| source.text == word || (source.lexeme && source.text.include?(word)) }
        .sort_by { |source|
          [
            source.text == word ? 0 : 1,
            standalone?(source, word) ? 0 : 1,
            source.text.end_with?(word) ? 0 : 1,
            source.text.length
          ]
        }
    end

    def standalone?(source, word) = Array(source.lexeme&.data&.dig("segments")).include?(word)

    def sources
      @sources ||= @release ? release_sources : phrase_sources + listening_sources
    end

    def release_sources
      lines = File.foreach(@release.join("validated.tsv"), chomp: true)
      header = lines.next.split("\t")
      path = header.index("path")
      sentence = header.index("sentence")
      loop.with_object([]) do |_, found|
        row = lines.next.split("\t")
        text = row[sentence].to_s
        next if @words.none? { |word| text.include?(word) }

        clip = @release.join("clips", row[path])
        next unless clip.exist?

        found << Source.new(text: text.gsub(NOT_HAN, ""), path: clip, lexeme: Lexeme.new(kind: :sentence, text:))
      end
    end

    def phrase_sources
      manifest = AppData.media_path(PHRASES)
      return [] unless manifest.exist?

      JSON.parse(manifest.read).fetch("clips", {}).filter_map do |_name, row|
        path = AppData.media_path(PHRASE_AUDIO).join(File.basename(row["path"].to_s))
        Source.new(text: row["sentence"].to_s.gsub(NOT_HAN, ""), path:, lexeme: nil) if path.exist?
      end
    end

    def listening_sources
      sentences = Lexeme.where(kind: :sentence, text: ListeningClips.all.map(&:text)).index_by(&:text)
      ListeningClips.all.filter_map do |row|
        path = AppData.media_path(LISTENING_AUDIO).join(row.clip)
        lexeme = sentences[row.text]
        Source.new(text: row.text.gsub(NOT_HAN, ""), path:, lexeme:) if lexeme && path.exist?
      end
    end

    def cut_from(source, word, word_rows)
      wav = convert(source.path)
      return nil if wav.nil?

      rows = source.text == word ? word_rows : source.lexeme && PronunciationTarget.new(source.lexeme).syllables
      return nil if rows.blank?

      start = rows.pluck("char").join.rindex(word)
      return nil if start.nil? || rows.size != source.text.length

      spans = @backend.syllable_spans(audio: File.binread(wav), syllables: rows)
      return nil if spans.nil? || spans.size != rows.size

      last = start + word.length - 1
      joint = last < rows.size - 1
      clip = trim(wav, window(spans, start, last), joint:)
      cut = grade(word, word_rows, clip, source.text, source.path)
      pace = (spans[last][1] - spans[start][0]) / word.length
      cut&.with(pace:, clean_db: clean_db(wav), onset_db: onset_db(clip, word_rows.first), joint:)
    end

    def window(spans, first, last)
      from = spans[first][0] - PAD_BEFORE_MS
      from = [from, spans[first - 1][1]].max if first.positive?
      to = spans[last + 1] ? spans[last][1] : spans[last][1] + PAD_AFTER_MS
      [[from, 0].max, to]
    end

    def grade(word, rows, wav, sentence, source)
      heard = padded(wav)
      return nil if heard.nil?

      result = @backend.grade(audio: File.binread(heard), text: word, syllables: rows, takes: 1)
      syllables = Array(result&.dig("syllables"))
      if syllables.size != rows.size || syllables.any? { |row| row.nil? || WEAK_LEVELS.include?(row["level"]) }
        return nil
      end

      return nil unless sandhi_heard?(word, rows, heard, syllables)

      score = result["overall"].to_i
      return nil if score < MIN_SCORE

      Cut.new(word:, sentence:, score:, wav:, source:, pace: CALM_MS.min, clean_db: CLEAN_DB, onset_db: ABRUPT_DB,
              joint: false)
    end

    def clean_db(wav)
      found = levels(wav).sort
      (found[found.size * 9 / 10] - found[found.size / 10]).round
    end

    def onset_db(clip, first)
      return ABRUPT_DB if first["key"].match?(SONORANTS)

      found = levels(clip)
      (found[1] - found.max).round
    end

    def levels(wav)
      File.binread(wav).byteslice(44..).unpack("s<*").each_slice(RATE * FRAME_MS / 1000).map { |frame|
        10 * Math.log10((frame.sum { |value| value * value } / frame.size.to_f) + 1)
      }
    end

    def sandhi_heard?(word, rows, wav, syllables)
      shifted = rows.each_index.reject { |index| rows[index]["tone"] == rows[index]["base_tone"] }
      return true if shifted.empty?

      plain = @backend.grade(audio: File.binread(wav), text: word, syllables: TextReading.unshifted(rows), takes: 1)
      heard = Array(plain&.dig("syllables"))
      shifted.all? { |index|
        rises?(syllables[index], rows[index]) ||
          tone_score(syllables[index]) >= tone_score(heard[index]) + SANDHI_MARGIN
      }
    end

    def rises?(syllable, row)
      curve = Array(syllable&.dig("contour", "curve"))
      row["tone"] == 2 && curve.any? && curve.last(RISE_POINTS).max - curve.first(RISE_POINTS).min >= RISE_ST
    end

    def tone_score(syllable) = syllable&.dig("cells", "tone", "score").to_i

    def convert(path)
      target = File.join(@tmp, "#{Digest::SHA1.hexdigest(path.to_s)}.wav")
      return target if File.exist?(target)

      ffmpeg("-i", path.to_s, "-ac", "1", "-ar", RATE.to_s, target) ? target : nil
    end

    def trim(wav, (from, to), joint:)
      seconds = (to - from) / 1000.0
      fade = FADE_MS / 1000.0
      tail = (joint ? JOINT_FADE_MS : FREE_FADE_MS) / 1000.0
      target = File.join(@tmp, "#{File.basename(wav, ".wav")}-#{from}-#{to}.wav")
      filters = "afade=t=in:st=0:d=#{fade},afade=t=out:st=#{(seconds - tail).round(3)}:d=#{tail}"
      ffmpeg("-ss", (from / 1000.0).to_s, "-t", seconds.to_s, "-i", wav, "-af", filters, target) ? target : nil
    end

    def padded(wav)
      target = "#{wav.delete_suffix(".wav")}-padded.wav"
      seconds = GRADE_PAD_MS / 1000.0
      filters = "adelay=#{GRADE_PAD_MS}|#{GRADE_PAD_MS},apad=pad_dur=#{seconds}"
      ffmpeg("-i", wav, "-af", filters, target) ? target : nil
    end

    def render(cut)
      tempo = (cut.pace / CALM_MS.min.to_f).clamp(SLOWEST_TEMPO, 1).round(3)
      filters = "atempo=#{tempo},loudnorm=I=-18:TP=-2"
      made = "#{cut.wav.delete_suffix(".wav")}.mp3"
      ffmpeg("-i", cut.wav, "-af", filters, "-codec:a", "libmp3lame", "-q:a", "4", made)
      made
    end

    def publish(cut, made)
      name = "#{Digest::SHA1.file(made).hexdigest[0, 16]}.mp3"
      audio = @out.join("audio")
      FileUtils.mkdir_p(audio)
      FileUtils.mv(made, audio.join(name))
      {"clip" => name, "sentence" => cut.sentence, "score" => cut.score, "pace" => cut.pace}
    end

    def ffmpeg(*)
      _output, status = Open3.capture2e("ffmpeg", "-y", "-loglevel", "error", *)
      status.success?
    end

    def existing
      manifest = @out.join("manifest.json")
      manifest.exist? ? JSON.parse(manifest.read).fetch("clips", {}) : {}
    end

    def write(clips)
      FileUtils.mkdir_p(@out)
      payload = {"source" => SOURCE, "license" => "CC0-1.0", "clips" => clips.sort.to_h}
      @out.join("manifest.json").write("#{JSON.pretty_generate(payload)}\n")
    end
  end
end
