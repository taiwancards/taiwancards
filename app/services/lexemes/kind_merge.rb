# frozen_string_literal: true

module Lexemes
  class KindMerge
    KINDS = %i[word collocation].freeze
    RESPELLED = {"接着" => "接著"}.freeze
    OWNED = {
      "collection_items" => %w[collection_id position],
      "sentence_words" => %w[sentence_id gdex],
      "lexeme_content_sources" => %w[content_source_id created_at]
    }.freeze
    LOOSE = %w[
      lexeme_memories
      lexeme_reviews
      lexeme_senses
      sense_examples
      pronunciation_attempts
      pronunciation_recordings
    ]
      .freeze

    Result = Data.define(:merged)

    def initialize(io: $stdout)
      @io = io
    end

    def call
      merged = duplicated.sum { |text| merge(text) }
      @io.puts("lexemes merged across word and collocation: #{merged}")
      Result.new(merged:)
    end

    def respell
      merged = respelled.sum { |loser, keeper| fold(keeper, loser) }
      @io.puts("lexemes merged across spelling: #{merged}")
      Result.new(merged:)
    end

    def drift? = duplicated.any?

    def misspelled? = respelled.any?

    def absorb(keeper, loser)
      ActiveRecord::Base.transaction do
        decks = Lexemes::Removal.decks_holding(raw, [loser.id])
        OWNED.each { |table, keys| repoint(table, keys, keeper, loser) }
        LOOSE.each { |table| move(table, keeper, loser) }
        relink(keeper, loser)
        adopt(keeper, loser)
        loser.destroy!
        Lexemes::Removal.tidy(raw, decks:, entries: [])
      end
    end

    private

    def respelled
      texts = RESPELLED.to_a.flatten
      rows = Lexeme.where(kind: KINDS, text: texts).in_order_of(:kind, KINDS).group_by(&:text)
      RESPELLED.filter_map { |from, to| [rows[from].first, rows[to].first] if rows[from] && rows[to] }
    end

    def fold(keeper, loser)
      ActiveRecord::Base.transaction do
        decks = Lexemes::Removal.decks_holding(raw, [loser.id])
        join_memories(keeper, loser)
        OWNED.each { |table, keys| repoint(table, keys, keeper, loser) }
        %w[lexeme_memories lexeme_reviews pronunciation_attempts pronunciation_recordings].each do |table|
          move(table, keeper, loser)
        end

        rename_in_shares(keeper, loser)
        loser.reload.destroy!
        Lexemes::Removal.tidy(raw, decks:, entries: [])
      end

      1
    end

    def join_memories(keeper, loser)
      LexemeMemory.where(lexeme: loser).find_each do |memory|
        kept = LexemeMemory.find_by(lexeme: keeper, user_id: memory.user_id, facet: memory.facet) or next
        LexemeReview.where(lexeme_memory: memory).update_all(lexeme_memory_id: kept.id, lexeme_id: keeper.id)
        memory.delete
      end
    end

    def rename_in_shares(keeper, loser)
      from, to = [loser, keeper].map { |lexeme| Lexeme.connection.quote(lexeme.text.to_json) }
      execute(
        "UPDATE deck_shares SET payload = replace(payload::text, #{from}, #{to})::jsonb " \
          "WHERE strpos(payload::text, #{from}) > 0"
      )
    end

    def raw = ActiveRecord::Base.connection.raw_connection

    def duplicated
      Lexeme.where(kind: KINDS).group(:text).having("count(*) > 1").count.keys
    end

    def merge(text)
      rows = Lexeme.where(kind: KINDS, text: text).order(:id).to_a
      keeper = rows.shift
      return 0 if rows.empty?

      rows.each { |loser| absorb(keeper, loser) }
      keeper.save! if keeper.changed?
      rows.size
    end

    def repoint(table, keys, keeper, loser)
      columns = (keys + ["lexeme_id"]).join(", ")
      execute(
        "INSERT INTO #{table} (#{columns}) " \
          "SELECT #{keys.join(", ")}, #{keeper.id} FROM #{table} WHERE lexeme_id = #{loser.id} " \
          "ON CONFLICT DO NOTHING"
      )
      execute("DELETE FROM #{table} WHERE lexeme_id = #{loser.id}")
    end

    def move(table, keeper, loser)
      execute("UPDATE #{table} SET lexeme_id = #{keeper.id} WHERE lexeme_id = #{loser.id}")
    end

    def relink(keeper, loser)
      execute(
        "INSERT INTO lexeme_links (parent_id, child_id, position, reading) " \
          "SELECT #{keeper.id}, child_id, position, reading FROM lexeme_links WHERE parent_id = #{loser.id} " \
          "ON CONFLICT DO NOTHING"
      )
      execute("DELETE FROM lexeme_links WHERE parent_id = #{loser.id}")
      execute(
        "INSERT INTO lexeme_links (parent_id, child_id, position, reading) " \
          "SELECT parent_id, #{keeper.id}, position, reading FROM lexeme_links WHERE child_id = #{loser.id} " \
          "ON CONFLICT DO NOTHING"
      )
      execute("DELETE FROM lexeme_links WHERE child_id = #{loser.id}")
    end

    def adopt(keeper, loser)
      stale, fresh = [keeper, loser].sort_by(&:updated_at)
      keeper.readings = stale.readings.merge(fresh.readings.compact_blank)
      keeper.meanings = stale.meanings.merge(fresh.meanings.compact_blank)
      keeper.data = stale.data.merge(fresh.data.compact_blank)
      loser.sources.each { |source| keeper.add_source(source) }
      keeper.audio_url = loser.audio_url if keeper.audio_url.blank?
    end

    def execute(sql) = Lexeme.connection.execute(sql)
  end
end
