# frozen_string_literal: true

module Graded
  class Spoken
    WORDS = JsonData.new("huayu/reader/spoken.json", default: {}, watch: true)

    Entry = Data.define(:word, :others)

    def self.for(text)
      rest = text.body
      WORDS.value.sort_by { |word, _| -word.length }.filter_map { |word, others|
        next unless rest.include?(word)

        rest = rest.gsub(word, " ")
        Entry.new(word:, others:)
      }
    end
  end
end
