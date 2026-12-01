# frozen_string_literal: true

module Huayu
  class SenseMeaningFiller
    SIDES = %w[en ru].freeze

    def initialize(io: $stdout)
      @io = io
    end

    def call
      changes = pending_changes
      Bulk.patch(
        target: "lexeme_senses",
        columns: {"meanings" => "jsonb"},
        rows: changes.map { |id, meanings, _origin| [id, meanings] }
      )
      copied = changes.count { |_id, _meanings, origin| origin == :entry }
      stored = changes.count { |_id, _meanings, origin| origin == :store }
      @io.puts(format("senses filled from the entry: %6d", copied))
      @io.puts(format("senses filled from our glosses : %6d", stored))
      {copied:, stored:}
    end

    private

    def pending_changes
      glosses = SenseGlossStore.read.group_by(&:word)
      rows = senses_to_fill(glosses.keys)
      senses_per_lexeme = rows.map(&:second).tally
      paged = Lexeme.page_headlines.pluck(:id).to_set

      rows.filter_map do |id, lexeme_id, gloss_zh, current, word, entry_meanings, page_meanings|
        single = senses_per_lexeme[lexeme_id] == 1
        from_entry = single && !paged.include?(lexeme_id) ? sides(entry_meanings) : {}
        from_store = sides(matching(glosses[word], gloss_zh)&.to_h&.transform_keys(&:to_s))
        from_store = from_store.reject { |side, text| page_meanings.to_h[side] == text } if single
        meanings = current.merge(from_entry, from_store)
        next if meanings == current

        origin = from_store.any? { |side, text| current[side] != text } ? :store : :entry
        [id, meanings, origin]
      end
    end

    def senses_to_fill(words)
      single = LexemeSense.group(:lexeme_id).having("count(*) = 1").select(:lexeme_id)
      senses = LexemeSense.joins(:lexeme)

      senses
        .where(lexeme_id: single)
        .or(senses.where(lexemes: {text: words}))
        .pluck(
          "lexeme_senses.id",
          "lexeme_senses.lexeme_id",
          "lexeme_senses.gloss_zh",
          "lexeme_senses.meanings",
          "lexemes.text",
          "lexemes.meanings",
          Arel.sql("lexemes.data -> '#{Lexeme::PAGE_KEY}' -> 'meanings'")
        )
    end

    def sides(source)
      return {} if source.nil?

      source.slice(*SIDES).transform_values(&:presence).compact
    end

    def matching(candidates, gloss_zh)
      return nil if candidates.nil? || gloss_zh.blank?

      candidates.find { |candidate| candidate.zh == gloss_zh } ||
        candidates.find { |candidate| ConcisedMarkup.definition(candidate.zh) == ConcisedMarkup.definition(gloss_zh) }
    end
  end
end
