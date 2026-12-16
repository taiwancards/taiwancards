# frozen_string_literal: true

module Huayu
  module PinyinSpelling
    BREAKS = JsonData.new("huayu/pinyin_breaks.json", default: [])
    SIZES = {2 => [2], 3 => [3], 4 => [2, 2]}.freeze
    HAN_ONLY = /\A\p{Han}+\z/
    OPEN_VOWEL = /\A[aāáǎàoōóǒòeēéěè]/i

    module_function

    def call(text, pinyin)
      syllables = pinyin.to_s.split
      return pinyin if syllables.size < 2 || syllables.size != text.to_s.length || !text.match?(HAN_ONLY)

      sizes = breaks[text] || SIZES[syllables.size]
      return pinyin if sizes.nil?

      rest = syllables.dup
      sizes.map { |size| joined(rest.shift(size)) }.join(" ")
    end

    def joined(syllables)
      syllables.reduce { |word, syllable| syllable.match?(OPEN_VOWEL) ? "#{word}'#{syllable}" : "#{word}#{syllable}" }
    end

    def breaks
      rows = BREAKS.value
      return @breaks if defined?(@rows) && @rows.equal?(rows)

      @breaks = rows.to_h { |row| [row.delete(" "), row.split.map(&:length)] }
      @rows = rows
      @breaks
    end
  end
end
