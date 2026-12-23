# frozen_string_literal: true

module Graded
  class TextWords
    KNOWN = "review"

    def initialize(tokens, user:)
      @lexemes = Array(tokens).filter_map(&:lexeme).uniq(&:id)
      @user = user
    end

    def total = @lexemes.size

    def saved_ids = @saved_ids ||= memories.map(&:first).to_set

    def known_ids = @known_ids ||= memories.filter_map { |id, state| id if state == KNOWN }.to_set

    def saved_count = saved_ids.size

    def known_percent
      return nil if total.zero?

      known_ids.size * 100 / total
    end

    def fresh = @lexemes.reject { |lexeme| saved_ids.include?(lexeme.id) }

    def add_fresh
      words = fresh
      Lexemes::Activator.new(user: @user).call_many(words)
      words.size
    end

    private

    def memories
      @memories ||= LexemeMemory
        .owned_by(@user)
        .active
        .where(lexeme_id: @lexemes.map(&:id))
        .distinct
        .pluck(:lexeme_id, :state)
    end
  end
end
