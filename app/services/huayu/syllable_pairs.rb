# frozen_string_literal: true

module Huayu
  module SyllablePairs
    LETTER = /[\p{Latin}ü]/i

    Letter = Data.define(:spelled, :plain, :apart)

    module_function

    def call(zhuyin, pinyin)
      above = zhuyin.to_s.split
      below = above.any? && split(pinyin.to_s, above)
      above.zip(below) if below
    end

    def split(pinyin, syllables)
      letters = letters_of(pinyin)
      return if letters.nil?

      from = 0
      parts = syllables.map do |syllable|
        size = size_at(letters, from, syllable)
        return nil if size.nil?

        taken = letters[from, size]
        from += size
        taken.map(&:spelled).join
      end

      parts if from == letters.size
    end

    def letters_of(pinyin)
      apart = false
      pinyin.scan(/#{SpokenTones::MARKED}|./mo).each_with_object([]) do |piece, letters|
        if piece.match?(SpokenTones::MARKED)
          return nil if letters.empty?

          letters << letters.pop.then { |last| last.with(spelled: last.spelled + piece) }
        elsif piece.match?(LETTER)
          vowel, = Zhuyin::TONED_VOWELS[piece.downcase]
          letters << Letter.new(spelled: piece, plain: vowel || piece.downcase, apart:)
          apart = false
        else
          apart = true
        end
      end
    end

    def size_at(letters, from, syllable)
      return written_size(letters, from, syllable) unless syllable.match?(/\p{Bopomofo}/)

      sound = ReadingForms.plain_zhuyin(SpokenTones.plain(syllable))
      Zhuyin::LONGEST_SYLLABLE.downto(1).find do |size|
        run = letters[from, size].to_a
        run.size == size &&
          run.drop(1).none?(&:apart) &&
          Zhuyin::KNOWN_SYLLABLES.include?(run.map(&:plain).join) &&
          Zhuyin.syllable_to_zhuyin(run.map(&:plain).join) == sound &&
          tone_of(run) == SpokenTones.zhuyin_tone(SpokenTones.plain(syllable))
      end
    end

    def written_size(letters, from, syllable)
      syllable.length if letters[from, syllable.length].to_a.map(&:spelled).join.casecmp?(syllable)
    end

    def tone_of(run) = Zhuyin.tone(SpokenTones.plain(run.map(&:spelled).join).downcase)
  end
end
