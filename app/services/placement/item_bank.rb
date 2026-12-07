# frozen_string_literal: true

module Placement
  class ItemBank
    CHOICES = 4
    SAMPLE = 24
    SENTENCE_SAMPLE = 40
    MIN_SENTENCES = 8
    HAN = /\p{Han}/
    BLANK = Huayu::CourseTasks::BLANK
    CHINESE = "zh-TW"
    STAGES = {"novice1" => 1, "novice2" => 2, "a1" => 3, "a2" => 4, "b1" => 5}.freeze
    SENTENCE_LENGTH = {"sentences" => 5..30, "listening_sentences" => 5..16}.freeze
    CONTENT_POS = %w[N V Vi Vs Vst Vp Vpt V-sep Vp-sep Vs-sep Vs-attr Vs-pred Id].freeze
    FUNCTION_POS_MOE = %w[代 助 介 連].freeze
    CONTEXT_LINES = 3
    ASIDE = /\s*[(（][^)）]*[)）]/

    TRADITIONAL_PAIRS = {
      "學" => "学",
      "灣" => "湾",
      "麼" => "么",
      "醫" => "医",
      "買" => "买",
      "讀" => "读",
      "覺" => "觉",
      "邊" => "边",
      "歲" => "岁",
      "鐵" => "铁"
    }.freeze

    GRAMMAR = [
      {
        grade: 5,
        prompt: "{}天氣不好，我們還是去了",
        answer: "雖然",
        choices: %w[雖然 因為 如果 除非]
      },
      {grade: 5, prompt: "越吃{}辣", answer: "越", choices: %w[越 更 最 太]},
      {grade: 6, prompt: "他{}沒來，而且沒說一聲", answer: "不但", choices: %w[不但 不管 不然 不過]},
      {grade: 6, prompt: "這件事{}我來說並不難", answer: "對", choices: %w[對 跟 給 從]}
    ].freeze

    def self.rejected
      stamp = Huayu::SentenceRejectStore.path.then { |path| path.exist? ? path.mtime : nil }
      return @rejected if @rejected && @rejected_stamp == stamp

      @rejected_stamp = stamp
      @rejected = Huayu::SentenceRejectStore.texts
    end

    def initialize(rng: Random.new, script: "zhuyin", locale: I18n.locale)
      @rng = rng
      @script = script == "pinyin" ? "pinyin" : "zhuyin"
      @locale = locale
    end

    def item_for(axis:, grade:, exclude_ids: [], exclude_keys: [])
      @exclude_ids = exclude_ids.to_set
      @exclude_keys = exclude_keys.to_set
      nearby(axis, grade.to_i).each do |level|
        item = build(axis, level)
        return item if item
      end

      nil
    end

    private

    def nearby(axis, grade)
      range = Plan.grades_for(axis)
      [grade, grade - 1, grade + 1].map { |level| level.clamp(range) }.uniq
    end

    def build(axis, grade)
      case axis
      when "lexis"
        lexis_item(grade)
      when "characters"
        character_item(grade)
      when "listening"
        listening_item(grade)
      when "listening_sentences", "sentences"
        sentence_item(axis, grade)
      when "grammar"
        grammar_item(grade)
      when "replies"
        reply_item(grade)
      when "tones"
        tone_item(grade)
      when "syllables"
        syllable_item(grade)
      when "script"
        script_item(grade)
      when "taiwan"
        taiwan_item
      when "traditional"
        traditional_item
      end
    end

    def item(axis, grade, choices, answer, key:, lexeme_id: nil, **rest)
      id = "#{axis}-#{key}"
      return nil if @exclude_keys.include?(id)

      order = (0...choices.length).to_a.shuffle(random: @rng)
      {
        "id" => id,
        "axis" => axis,
        "grade" => grade,
        "guess" => 1.0 / choices.length,
        "choices" => order.map { |index| choices[index] },
        "answer" => order.index(answer),
        "lexeme_id" => lexeme_id,
        "choice_lang" => CHINESE,
        "prompt_lang" => CHINESE
      }.merge(rest.transform_keys(&:to_s)).compact
    end

    def sample(scope, count)
      ids = scope.where.not(id: @exclude_ids.to_a).pluck(:id).sort.sample(count, random: @rng)
      scope.where(id: ids).to_a.sort_by { |lexeme| ids.index(lexeme.id) }
    end

    def lexemes(grade, kinds = %i[character word])
      Lexeme
        .unrestricted
        .where(kind: kinds)
        .at_level(grade)
        .where("lexemes.data ? 'tocfl_level'")
        .where("lexemes.meanings ? :key OR lexemes.meanings ? 'en'", key: Locales.key(@locale))
    end

    def lexis_item(grade)
      pool = sample(lexemes(grade), SAMPLE)
      target = pool.first || return
      meaning_item("lexis", grade, target, pool, prompt: target.text, hint: target.reading("zhuyin"))
    end

    def character_item(grade)
      pool = sample(lexemes(grade, %i[character]), SAMPLE)
      target = pool.first || return
      meaning_item("characters", grade, target, pool, prompt: target.text)
    end

    def listening_item(grade)
      pool = sample(lexemes(grade, %i[word]), SAMPLE * 2)
      target = pool.find { |lexeme| listenable?(lexeme) && clip_for(lexeme) } || return
      clip = clip_for(target)
      audio = {"url" => Huayu::MoeAudio.clip_url(clip.scope, clip.id), "stop_ms" => clip.head_ms.to_i}

      meaning_item("listening", grade, target, pool, audio:)
    end

    def listenable?(lexeme)
      return false if lexeme.text.scan(HAN).length < 2

      tags = lexeme.data["pos"].to_s.split("/")
      return false if tags.any? && !tags.all? { |tag| CONTENT_POS.include?(tag) }

      !Array(lexeme.data["pos_moe"]).intersect?(FUNCTION_POS_MOE)
    end

    def clip_for(lexeme) = Huayu::MoeAudio.for(lexeme.text, zhuyin: lexeme.reading("zhuyin"))

    def meaning_item(axis, grade, target, pool, **extra)
      _target, language, answer = gloss_of(target) || return
      others = pool.reject { |lexeme| lexeme.id == target.id }.filter_map { |lexeme| gloss_of(lexeme) }
      distractors = distinct_texts(answer, others.select { |_lexeme, lang, _text| lang == language }.map(&:last))
      return nil if distractors.length < CHOICES - 1

      item(axis, grade, [answer, *distractors], 0, key: target.id, lexeme_id: target.id, choice_lang: language, **extra)
    end

    def gloss_of(lexeme)
      language = Locales.picked(lexeme.meanings, @locale)
      text = Locales.pick(lexeme.meanings, @locale)
      text = text.join("; ") if text.is_a?(Array)
      [lexeme, language == "ind" ? "id" : language, text.to_s] if text.present?
    end

    def distinct_texts(answer, candidates)
      taken = [glosses(answer)]
      candidates.each_with_object([]) do |text, chosen|
        break chosen if chosen.length == CHOICES - 1

        parts = glosses(text)
        next if taken.any? { |other| other.intersect?(parts) }

        taken << parts
        chosen << text
      end
    end

    def glosses(text) = text.to_s.downcase.split(/[;,；，、]/).map(&:strip).compact_blank.to_set

    def sentence_item(axis, grade)
      rows, language = sentence_pool(axis, grade) || return
      lexeme_id, text, meaning = rows.first
      distractors = distinct_texts(meaning, rows.drop(1).map(&:last))
      return nil if distractors.length < CHOICES - 1

      extra = if axis == "listening_sentences"
        {audio: {"url" => Huayu::ListeningClips.clip_url(Huayu::ListeningClips.for_text(text).clip)}}
      else
        {prompt: text}
      end

      item(axis, grade, [meaning, *distractors], 0, key: lexeme_id, lexeme_id:, choice_lang: language, **extra)
    end

    def sentence_pool(axis, grade)
      scope = sentence_scope(axis, grade)
      own = Locales.key(@locale)
      rows = sentence_rows(scope, own, axis)
      return [rows, @locale.to_s] if rows.length >= MIN_SENTENCES
      return nil if Locales::OWN_SENTENCES_ONLY.include?(@locale.to_s)

      rows = sentence_rows(scope, Locales::DEFAULT, axis)
      [rows, Locales::DEFAULT] if rows.length >= CHOICES
    end

    def sentence_scope(axis, grade)
      scope = Lexeme
        .where(kind: :sentence)
        .unrestricted
        .visible_to(nil)
        .joins(:sentence_profile)
        .where(sentence_profiles: {tocfl_index: grade})
        .where
        .not(id: @exclude_ids.to_a)
      axis == "listening_sentences" ? scope.voiced_sentences : scope.where(sentence_profiles: {tocfl_exact: true})
    end

    def sentence_rows(scope, key, axis)
      length = SENTENCE_LENGTH.fetch(axis)
      rejected = self.class.rejected
      ids = scope.where("lexemes.meanings ? :key", key:).pluck(:id).sort.sample(SENTENCE_SAMPLE, random: @rng)
      Lexeme
        .where(id: ids)
        .pluck(:id, :text, Arel.sql("lexemes.meanings ->> #{Lexeme.connection.quote(key)}"))
        .sort_by { |id, _text, _meaning| ids.index(id) }
        .select { |_id, text, meaning|
          meaning.present? && length.cover?(text.scan(HAN).length) && !rejected.include?(text)
        }
        .select { |_id, text, _meaning| axis != "listening_sentences" || Huayu::ListeningClips.for_text(text) }
    end

    def grammar_item(grade)
      return fixed_grammar_item(grade) if grade > STAGES.values.max

      course_item("grammar", "cloze", grade) do |lesson, exercise|
        {prompt: exercise.zh, hint: exercise.prompt(@locale)}
      end
    end

    def reply_item(grade)
      course_item("replies", "reply", grade) do |lesson, exercise|
        lines = lesson.context(lesson.target_of(exercise), CONTEXT_LINES).presence || next
        {
          context: lines.map { |line|
            {"who" => Huayu::CourseLessons.speaker(line.who)&.label(@locale) || line.who, "zh" => line.zh}
          }
        }
      end
    end

    def course_item(axis, kind, grade)
      tasks = Huayu::CourseLessons
        .lessons
        .select { |lesson| STAGES[lesson.stage] == grade }
        .flat_map { |lesson|
          lesson.exercises.each_with_index.filter_map { |exercise, index|
            [lesson, exercise, index] if exercise.kind == kind
          }
        }
        .reject { |lesson, _exercise, index| @exclude_keys.include?("#{axis}-#{lesson.slug}-#{index}") }
        .reject { |_lesson, exercise, _index|
          ([exercise.zh] + exercise.options).any? { |text| Huayu::CoursePersona.slots?(text) }
        }
      lesson, exercise, index = tasks.sample(random: @rng) || return
      extra = yield(lesson, exercise) || return

      item(axis, grade, exercise.options, exercise.answer.to_i, key: "#{lesson.slug}-#{index}", **extra)
    end

    def fixed_grammar_item(grade)
      rows = GRAMMAR.each_with_index.select { |row, index|
        row[:grade] == grade && !@exclude_keys.include?("grammar-fixed-#{index}")
      }
      row, index = rows.sample(random: @rng) || return

      item(
        "grammar",
        row[:grade],
        row[:choices],
        row[:choices].index(row[:answer]),
        key: "fixed-#{index}",
        prompt: row[:prompt].sub("{}", BLANK)
      )
    end

    def voiced_characters(grade)
      sample(lexemes(grade, %i[character]), SAMPLE).select { |lexeme|
        Huayu::CnsVoice.covers?(lexeme.reading("zhuyin"))
      }
    end

    def tone_item(grade)
      target = voiced_characters(grade).find { |lexeme| Huayu::ToneDrill.tone_of(lexeme.reading("zhuyin")) } || return
      tone = Huayu::ToneDrill.tone_of(target.reading("zhuyin"))
      clip = Huayu::CnsVoice.alternating(target.reading("zhuyin"), @rng.rand(2))
      choices = Huayu::ToneDrill::TONES.map(&:to_s)

      item(
        "tones",
        grade,
        choices,
        choices.index(tone.to_s),
        key: target.id,
        lexeme_id: target.id,
        choice_lang: nil,
        audio: {"url" => Huayu::CnsVoice.clip_url(clip.voice, clip.key)}
      )
    end

    def syllable_item(grade)
      voiced = voiced_characters(grade)
      target = voiced.first || return
      answer = target.reading(@script).presence || return
      neighbors = lexemes(grade, %i[character])
        .where
        .not(id: target.id)
        .limit(SAMPLE * 4)
        .filter_map { |lexeme| lexeme.reading(@script).presence }
        .uniq
        .reject { |reading| reading == answer }
        .sort_by { |reading| [-common_prefix(reading, answer), reading] }
        .first(CHOICES * 2)
      return nil if neighbors.length < CHOICES - 1

      clip = Huayu::CnsVoice.alternating(target.reading("zhuyin"), @rng.rand(2))
      item(
        "syllables",
        grade,
        [answer, *neighbors.sample(CHOICES - 1, random: @rng)],
        0,
        key: target.id,
        lexeme_id: target.id,
        choice_lang: nil,
        audio: {"url" => Huayu::CnsVoice.clip_url(clip.voice, clip.key)}
      )
    end

    def common_prefix(left, right)
      length = [left.length, right.length].min
      (0...length).find { |index| left[index] != right[index] } || length
    end

    def script_item(grade)
      pool = sample(lexemes(grade, %i[character]), SAMPLE)
      target = pool.find { |lexeme| lexeme.reading("zhuyin").present? } || return
      reading = target.reading("zhuyin")
      distractors = pool
        .reject { |other| other.id == target.id || other.reading("zhuyin") == reading }
        .map(&:text)
        .uniq
        .first(CHOICES - 1)
      return nil if distractors.length < CHOICES - 1

      item(
        "script",
        grade,
        [target.text, *distractors],
        0,
        key: target.id,
        lexeme_id: target.id,
        prompt: reading,
        prompt_lang: nil
      )
    end

    def taiwan_item
      return nil unless Locales.compares_china?(@locale)

      markers = ChinaMarker.where(active: true).band_hard.where.not(taiwan_form: [nil, ""]).to_a.shuffle(random: @rng)
      words = Lexeme
        .unrestricted
        .where(kind: %i[word character], text: markers.map(&:taiwan_form))
        .index_by(&:text)
      markers.each do |marker|
        meaning = words[marker.taiwan_form]&.then { |lexeme| gloss_of(lexeme)&.last }.to_s.gsub(ASIDE, "").strip
        next if meaning.blank? || marker.word == marker.taiwan_form

        found = item(
          "taiwan",
          1,
          [marker.taiwan_form, marker.word],
          0,
          key: marker.id,
          prompt: meaning,
          prompt_lang: nil
        )
        return found if found
      end

      nil
    end

    def traditional_item
      unused = TRADITIONAL_PAIRS.keys.reject { |glyph| @exclude_keys.include?("traditional-#{glyph}") }
      traditional = unused.sample(random: @rng) || return
      others = (TRADITIONAL_PAIRS.keys - [traditional]).sample(CHOICES - 1, random: @rng)

      item("traditional", 1, [traditional, *others], 0, key: traditional, prompt: TRADITIONAL_PAIRS.fetch(traditional))
    end
  end
end
