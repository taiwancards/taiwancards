# frozen_string_literal: true

module Huayu
  module SpokenTones
    HAN = /\p{Han}/
    CHANGING = /[一不]/
    CITATION = {ToneSandhi::YI => 1, ToneSandhi::BU => 4}.freeze
    TABLE = JsonData.new("huayu/yi_bu_tones.json", default: {})
    ALTERNATIVES = " / "
    ERHUA = "兒"
    ERHUA_TAIL = /(?<=[[:alpha:]])r(?![[:alpha:]])/

    module_function

    def call(text, reading, words: nil)
      return reading if reading.blank? || !changing?(text)

      chars = text.scan(HAN)
      tones = spoken(text, chars, base_tones(text, reading), TextReading.spoken_words(words, chars).map(&:join))
      respell(text, reading, tones)
    end

    def pair(text, zhuyin, pinyin, words: nil)
      call(text, {"zhuyin" => zhuyin, "pinyin" => pinyin}, words:).values_at("zhuyin", "pinyin")
    end

    def changing?(text) = text.to_s.length > 1 && text.match?(CHANGING)

    def across(text, units)
      return Array.new(units.size) unless changing?(text)

      chars = text.scan(HAN)
      words = units.map(&:first)
      sizes = words.map { |word| word.scan(HAN).size }
      return Array.new(units.size) unless sizes.sum == chars.size

      tones = spoken(text, chars, units.flat_map { |unit, reading| base_tones(unit, reading) }, words)
      sizes.map { |size| tones.shift(size) }
    end

    def spoken(text, chars, base_tones, words)
      ToneSandhi.yi_bu_tones(
        chars:,
        base_tones:,
        phrase_starts: TextReading.phrase_starts(text),
        word_ends: TextReading.word_ends(words, chars.size),
        fixed: fixed(chars, words.map { |word| word.scan(HAN) })
      )
    end

    def fixed(chars, words)
      table = TABLE.value
      found = places(chars.join, table.fetch("anywhere", {}))
      from = 0
      words.each do |word|
        if word.size > 1
          places(word.join, table.fetch("words", {})).each { |index, tone| found[from + index] = tone }
        end

        from += word.size
      end

      found
    end

    def places(text, table)
      return {} unless text.match?(CHANGING)

      table.each_with_object({}) do |(word, tones), found|
        at = -1
        while (at = text.index(word, at + 1))
          spots = word.each_char.with_index.filter_map { |char, index| at + index if CITATION.key?(char) }
          spots.zip(tones.chars) { |spot, tone| found[spot] = tone.to_i }
        end
      end
    end

    def base_tones(text, reading)
      chars = text.scan(HAN)
      written = written_tones(reading.to_h)
      spelled = spelled_chars(chars, written.size)
      tones = spelled ? spelled.zip(written) : []
      chars.map do |char|
        tone = (tones.shift.last if tones.first&.first == char)
        CITATION.fetch(char, tone.to_i)
      end
    end

    def written_tones(reading)
      zhuyin = first_variant(reading["zhuyin"])
      return zhuyin.split(/[[:space:]]+/).map { |syllable| zhuyin_tone(syllable) } if zhuyin.present?

      syllables(first_variant(reading["pinyin"])).map { |syllable| Zhuyin.tone(syllable) }
    end

    def syllables(pinyin)
      parts = Zhuyin.syllabify(pinyin) || Zhuyin.syllabify(pinyin.to_s.gsub(ERHUA_TAIL, ""))
      Array(parts).map { |part| part["pinyin"].to_s }
    end

    def first_variant(value) = value.to_s.split(ALTERNATIVES).first.to_s.strip

    def spelled_chars(chars, size)
      return chars if chars.size == size

      full = chars.reject.with_index { |char, index| char == ERHUA && index.positive? }
      full if full.size == size
    end

    def respell(text, reading, tones)
      return reading if reading.blank? || tones.nil?

      targets = text.scan(HAN).zip(tones).map { |char, tone| [char, (tone if CITATION.key?(char))] }
      changed = {"zhuyin" => method(:zhuyin), "pinyin" => method(:pinyin)}.filter_map do |key, spell|
        value = reading[key]
        if value.present?
          [key, value.split(ALTERNATIVES).map { |variant| spell.call(variant, targets) }.join(ALTERNATIVES)]
        end
      end

      reading.merge(changed.to_h)
    end

    def zhuyin(variant, targets)
      syllables = variant.split(/[[:space:]]+/).reject(&:empty?)
      tones = aligned(targets, syllables.size)
      return variant if tones.nil?

      syllables
        .zip(tones)
        .map { |syllable, tone|
          tone ? ReadingQuery.toned_zhuyin(ReadingForms.plain_zhuyin(syllable), tone) : syllable
        }
        .join(" ")
    end

    def pinyin(variant, targets)
      syllables = syllables(variant)
      tones = aligned(targets, syllables.size)
      return variant if tones.nil?

      out = +""
      from = 0
      syllables.zip(tones) do |syllable, tone|
        at = variant.downcase.index(syllable.downcase, from)
        return variant if at.nil?

        stop = at + syllable.length
        out << variant[from...at] << (tone ? toned(variant[at...stop], tone) : variant[at...stop])
        from = stop
      end

      out << variant[from..]
    end

    def aligned(targets, size)
      chars = spelled_chars(targets.map(&:first), size)
      return nil if chars.nil?

      if chars.size < targets.size
        targets = targets.reject.with_index { |(char, _), index| char == ERHUA && index.positive? }
      end

      targets.map(&:last)
    end

    def toned(syllable, tone)
      spelled = ReadingForms.marked_pinyin(syllable.downcase, tone)
      syllable.match?(/\A\p{Lu}/) ? spelled.capitalize : spelled
    end

    def zhuyin_tone(syllable)
      return ToneSandhi::NEUTRAL if syllable.include?(ReadingQuery::NEUTRAL)

      syllable.each_char.filter_map { |char| ReadingQuery::TONE_BY_MARK[char] }.first || 1
    end
  end
end
