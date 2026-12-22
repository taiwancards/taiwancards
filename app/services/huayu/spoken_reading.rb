# frozen_string_literal: true

module Huayu
  module SpokenReading
    HAN = /\p{Han}/
    NEUTRAL = "˙"
    WORD_KINDS = %w[word collocation measure_word].freeze
    SPLITS = {"都會" => %w[都 會]}.freeze
    DISTRICT = "區"
    COMMON_NOUN = /\A\p{Ll}/
    INSIDE_WORDS = {
      "和" => {"pinyin" => "hé", "zhuyin" => "ㄏㄜˊ"}.freeze,
      "個" => {"pinyin" => "gè", "zhuyin" => "ㄍㄜˋ"}.freeze,
      "應" => {"pinyin" => "yìng", "zhuyin" => "ㄧㄥˋ"}.freeze,
      "給" => {"pinyin" => "jǐ", "zhuyin" => "ㄐㄧˇ"}.freeze,
      "處" => {"pinyin" => "chù", "zhuyin" => "ㄔㄨˋ"}.freeze
    }.freeze

    TABLE = JsonData.new("huayu/spoken_readings.json")
    SIDES = %w[
      before
      after
      last_before
      first_after
      ending
      starting
      last_ending
      first_starting
      closing
      closing_ending
      ahead
    ]
      .freeze
    PAUSE = ""
    DIGIT = "0"

    module_function

    def in_context(text, units)
      return [] if units.count { |unit| unit.match?(HAN) } < 2 || units.none? { |unit| contexts.key?(unit) }

      starts = positions(text, units)
      units.each_with_index.map do |unit, index|
        choice = contexts[unit]
        chosen(choice, clues(text, units, starts, index)) if choice
      end
    end

    def unlisted(text) = SegmentationVocabulary.reading(text) || listed_reading(text)

    def reset!
      TABLE.reset!
      @contexts = nil
    end

    def contexts
      @contexts ||= TABLE.value.fetch("contexts", {}).transform_values do |entry|
        {usual: written(entry["usual"]), evidence: entry["evidence"].transform_values { |readings| weighed(readings) }}
      end
    end

    def weighed(readings)
      readings.each_with_object({}) do |(pinyin, shares), found|
        reading = written(pinyin)
        shares.each { |share, texts| texts.each { |text| found[text] = [share.to_i, reading] } }
      end
    end

    def chosen(choice, clues)
      found = SIDES.each_with_index.flat_map do |side, rank|
        known = choice[:evidence][side]
        known ? clues.fetch(side, []).filter_map { |text| known[text]&.then { |share, said| [share, -rank, said] } } : []
      end

      found.max_by { |share, rank, _| [share, rank] }&.last || choice[:usual]
    end

    def clues(text, units, starts, index)
      earlier = clause(text, units, starts, index, -1)
      later = clause(text, units, starts, index, 1)
      before = earlier.first || edge(text, starts[index] - 1)
      after = later.first || edge(text, starts[index] + units[index].length)
      found = {"before" => [before], "after" => [after], "ending" => [before[-1]], "starting" => [after[0]]}
      found.update("first_after" => [after], "first_starting" => [after[0]]) if before == PAUSE
      found.update("last_before" => [before], "last_ending" => [before[-1]]) if after == PAUSE
      return found if later.size < 2

      found.update("ahead" => later.drop(1), "closing" => [later.last], "closing_ending" => [later.last[-1]])
    end

    def clause(text, units, starts, index, step)
      found = []
      while (following = index + step).between?(0, units.size - 1)
        left, right = [index, following].minmax
        break unless starts[left] + units[left].length == starts[right] && units[following].match?(HAN)

        found << units[following]
        index = following
      end

      found
    end

    def edge(text, at) = at >= 0 && text[at]&.match?(/\p{Nd}/) ? DIGIT : PAUSE

    def positions(text, units)
      from = 0
      units.map do |unit|
        start = text.index(unit, from) || from
        from = start + unit.length
        start
      end
    end

    def listed_reading(text) = TABLE.value.dig("words", text)&.then { |pinyin| written(pinyin) }

    def written(pinyin) = {"pinyin" => pinyin, "zhuyin" => Zhuyin.from_pinyin(pinyin)}.freeze

    def lexemes_for(texts)
      Lexeme.where(kind: TextAnalyzer::TOKEN_KINDS, text: texts.uniq).order(:id).group_by(&:text)
    end

    def pick(lexemes, standalone: true)
      known = Array(lexemes).select { |lexeme| lexeme.readings["pinyin"].present? }
      return nil if known.empty?

      word = WORD_KINDS.lazy.filter_map { |kind| known.find { |lexeme| lexeme.kind == kind } }.first
      return word&.readings if known.first.text.length > 1

      character = known.find(&:character?)
      return INSIDE_WORDS[character&.text] || character&.readings || word&.readings unless standalone
      return word.readings if word&.readings&.dig("zhuyin").to_s.start_with?(NEUTRAL)

      (character || word)&.readings
    end

    def word?(lexemes)
      Array(lexemes).any? { |lexeme| lexeme.word? && lexeme.readings["pinyin"].to_s.match?(COMMON_NOUN) }
    end

    def resplit(tokens)
      tokens.each_with_index.flat_map do |token, index|
        parts = SPLITS[token]
        next [token] if parts.nil? || tokens[index + 1]&.start_with?(DISTRICT)

        parts
      end
    end

    def pieces(text, known)
      found = []
      from = 0
      while from < text.length
        size = (text.length - from).downto(2).find { |length| known.call(text[from, length]) } || 1
        found << text[from, size]
        from += size
      end

      found
    end

    def substrings(text)
      (0...text.length).flat_map { |from| (2..(text.length - from)).map { |size| text[from, size] } }
    end
  end
end
