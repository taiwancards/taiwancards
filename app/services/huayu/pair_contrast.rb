# frozen_string_literal: true

module Huayu
  class PairContrast
    TONE_MARKS = /[ˊˇˋ˙]/

    def initialize(words)
      @words = words
    end

    def marks
      @marks ||= begin
        common = @words.map { |word| word.zh.chars.to_set }.reduce(:&)
        if common.any?
          @words.map { |word| word.zh.chars.map { |char| (:form unless common.include?(char)) } }
        elsif homophones?
          tones = syllables.transpose.map { |column| column.map { |syllable| tone(syllable) }.uniq.size > 1 }
          @words.map { tones.map { |differs| (:tone if differs) } }
        else
          @words.map { |word| Array.new(word.zh.length) }
        end
      end
    end

    def marks_for(word) = marks[@words.index(word)]

    private

    def syllables
      @syllables ||= @words.map { |word| SpokenTones.plain(word.zhuyin.to_s).split }
    end

    def homophones?
      lengths = @words.map { |word| word.zh.length }.uniq
      return false unless lengths.size == 1 && syllables.all? { |list| list.size == lengths.first }

      syllables.map { |list| list.map { |syllable| syllable.gsub(TONE_MARKS, "") } }.uniq.size == 1
    end

    def tone(syllable) = syllable[TONE_MARKS] || ""
  end
end
