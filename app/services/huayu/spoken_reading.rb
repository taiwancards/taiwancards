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
      "和" => "hé",
      "個" => "gè",
      "應" => "yìng",
      "給" => "jǐ",
      "處" => "chù",
      "倒" => "dào",
      "假" => "jià",
      "冠" => "guàn",
      "吐" => "tǔ",
      "塞" => "sè",
      "待" => "dài",
      "悶" => "mèn",
      "挑" => "tiǎo",
      "擰" => "nìng",
      "教" => "jiào",
      "數" => "shù",
      "晃" => "huǎng",
      "炸" => "zhà",
      "空" => "kōng",
      "累" => "lěi",
      "縫" => "fèng",
      "長" => "zhǎng"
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
      size
    ]
      .freeze
    MARKUP = /\A[\[\]]*\z/
    CLOSED = /\A[」』\[\]]*\z/
    PAUSE = ""
    DIGIT = "0"

    module_function

    def in_context(text, units)
      return [] if alone?(text, units)

      set = phrased(text)
      return [] if set.empty? && units.none? { |unit| contexts.key?(unit) }

      starts = positions(text, units)
      units.each_with_index.map do |unit, index|
        choice = contexts[unit]
        set[[starts[index], unit]] || (chosen(choice, clues(text, units, starts, index)) if choice)
      end
    end

    def phrased(text)
      TABLE.value.fetch("phrases", {}).each_with_object({}) do |(phrase, readings), found|
        text.to_enum(:scan, phrase).each do
          from = Regexp.last_match.begin(0)
          readings.each do |unit, pinyin|
            phrase.to_enum(:scan, unit).each { found[[from + Regexp.last_match.begin(0), unit]] = written(pinyin) }
          end
        end
      end
    end

    def alone?(text, units) = units.one? { |unit| unit.match?(HAN) } && !text.match?(/\p{Nd}/)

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
        if known
          clues.fetch(side, []).filter_map { |text|
            known[text]&.then { |share, said|
              [share, -rank, said]
            }
          }
        else
          []
        end
      end

      found.max_by { |share, rank, _| [share, rank] }&.last || choice[:usual]
    end

    def clues(text, units, starts, index)
      earlier = clause(text, units, starts, index, -1)
      later = clause(text, units, starts, index, 1)
      before = earlier.first || edge(text, starts[index] - 1)
      after = later.first || edge(text, starts[index] + units[index].length)
      found = {
        "before" => [before],
        "after" => [after],
        "ending" => [before[-1]],
        "starting" => [after[0]],
        "size" => [before.length.to_s]
      }
      if before == PAUSE
        found["first_after"] = [after]
        found["first_starting"] = [after[0]]
      end
      if after == PAUSE
        found["last_before"] = [before]
        found["last_ending"] = [before[-1]]
      end
      return found if later.size < 2

      found.update("ahead" => later.drop(1), "closing" => [later.last], "closing_ending" => [later.last[-1]])
    end

    def clause(text, units, starts, index, step)
      found = []
      while (following = index + step).between?(0, units.size - 1)
        left, right = [index, following].minmax
        gap = text[(starts[left] + units[left].length)...starts[right]]
        break unless units[following].match?(HAN) && beside?(gap, step)

        found << units[following]
        index = following
      end

      found
    end

    def beside?(gap, step) = gap.to_s.match?(step.negative? ? CLOSED : MARKUP)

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
      return inside(character) || word&.readings unless standalone
      return word.readings if word&.readings&.dig("zhuyin").to_s.start_with?(NEUTRAL)

      (character || word)&.readings
    end

    def inside(character) = INSIDE_WORDS[character&.text]&.then { |pinyin| written(pinyin) } || character&.readings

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
