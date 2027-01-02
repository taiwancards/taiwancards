# frozen_string_literal: true

module Huayu
  class CharacterWords
    PLACES = %w[all start middle end].freeze
    FIRST = 10
    MORE = 30
    COMMON_RANK = 30_000
    COMMON = "lexemes.level_index IS NOT NULL OR COALESCE(lexemes.freq_rank <= #{COMMON_RANK}, FALSE)".freeze
    ORDER = Arel.sql("(#{COMMON}) DESC, lexemes.score ASC NULLS LAST, lexemes.text")
    WITHIN = {
      "all" => "TRUE",
      "start" => "starts_with(lexemes.text, :char)",
      "middle" => "NOT starts_with(lexemes.text, :char) AND right(lexemes.text, :size) <> :char",
      "end" => "right(lexemes.text, :size) = :char"
    }.freeze
    TALLY = WITHIN.transform_values { |condition| "count(*) FILTER (WHERE #{condition})".freeze }.freeze

    Listing = Data.define(:place, :page, :words, :counts) do
      def total = counts.fetch(place)

      def left = [total - FIRST - ((page - 1) * MORE), 0].max
    end

    def initialize(character, user:, reading: nil, except: nil)
      @character = character
      @user = user
      @reading = reading
      @except = except
    end

    def counts
      @counts ||= PLACES.zip(scope.pick(*PLACES.map { |place| Arel.sql(TALLY.fetch(place), **binds) })).to_h
    end

    def listing(place: "all", page: 1)
      offset = page == 1 ? 0 : FIRST + ((page - 2) * MORE)
      words = scope.where(WITHIN.fetch(place), binds).order(ORDER).offset(offset).limit(page == 1 ? FIRST : MORE).to_a
      Listing.new(place:, page:, words:, counts:)
    end

    private

    def scope
      Lexeme
        .visible_to(@user)
        .where(kind: :word, id: links.select(:parent_id))
        .where.not(text: @character.text)
    end

    def links
      found = LexemeLink.where(child_id: @character.id)
      return found.where(reading: @reading) if @reading
      return found.where(reading: nil).or(found.where.not(reading: @except)) if @except

      found
    end

    def binds = {char: @character.text, size: @character.text.length}
  end
end
