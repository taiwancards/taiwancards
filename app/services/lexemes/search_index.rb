# frozen_string_literal: true

module Lexemes
  class SearchIndex
    KEY = "hokkien"
    CHANGING = "char_length(text) > 1 AND text ~ '#{Huayu::SpokenTones::CHANGING.source}'".freeze

    Result = Data.define(:reindexed) do
      def to_s = "search index rebuilt: #{reindexed}"
    end

    def call
      rows = pending
      rows.each { |lexeme| lexeme.update_column(:search_text, lexeme.search_text) }
      Result.new(reindexed: rows.length)
    end

    def drift? = pending.any?

    private

    def pending
      @pending ||= scope.select do |lexeme|
        lexeme.rebuild_search_text
        lexeme.search_text_changed?
      end
    end

    def scope
      entries = Lexeme.where.not(kind: :sentence)
      entries.where("data ? :key", key: KEY).or(entries.where(CHANGING))
    end
  end
end
