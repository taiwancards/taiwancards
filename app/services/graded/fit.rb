# frozen_string_literal: true

module Graded
  class Fit
    NEW_SHARE = 0.08

    def initialize(words)
      @indexes = words.index_with { |word| Levels.index_of(word) }.compact
      @words = words.select { |word| @indexes.key?(word) }
    end

    def level = Levels.all.find { |level| new_share(level) <= NEW_SHARE }

    def new_share(level)
      return 0.0 if @words.empty?

      @words.count { |word| @indexes[word] > level.index }.fdiv(@words.size)
    end

    def outside(level) = @indexes.select { |_word, index| index > level.index }.keys

    def words = @indexes.keys
  end
end
