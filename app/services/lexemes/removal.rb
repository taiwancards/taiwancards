# frozen_string_literal: true

module Lexemes
  module Removal
    SEPARATOR = "\u001F"

    FORGET_IN_SNAPSHOTS = <<~SQL
      WITH touched AS (
        SELECT shares.id, jsonb_set(shares.payload, '{decks}', (
          SELECT coalesce(jsonb_agg(
            jsonb_set(deck, '{items}', coalesce((
              SELECT jsonb_agg(item ORDER BY item_position)
              FROM jsonb_array_elements(deck -> 'items') WITH ORDINALITY AS items(item, item_position)
              WHERE (item ->> 0) || chr(31) || (item ->> 1) <> ALL($1::text[])
            ), '[]'::jsonb))
            ORDER BY deck_position
          ), '[]'::jsonb)
          FROM jsonb_array_elements(shares.payload -> 'decks') WITH ORDINALITY AS decks(deck, deck_position)
        )) AS payload
        FROM deck_shares shares
        WHERE jsonb_typeof(shares.payload -> 'decks') = 'array' AND EXISTS (
          SELECT 1 FROM jsonb_array_elements(shares.payload -> 'decks') AS decks(deck),
            jsonb_array_elements(deck -> 'items') AS items(item)
          WHERE (item ->> 0) || chr(31) || (item ->> 1) = ANY($1::text[])
        )
      )
      UPDATE deck_shares SET
        payload = touched.payload,
        cards_count = (
          SELECT count(*) FROM jsonb_array_elements(touched.payload -> 'decks') AS decks(deck),
            jsonb_array_elements(deck -> 'items') AS items(item)
        )
      FROM touched
      WHERE deck_shares.id = touched.id
    SQL
      .squish

    RECOUNT_DECKS = <<~SQL
      UPDATE collections SET items_count = (
        SELECT count(*) FROM collection_items items WHERE items.collection_id = collections.id
      )
      WHERE id = ANY($1::bigint[])
    SQL
      .squish

    DECKS_HOLDING = "SELECT DISTINCT collection_id FROM collection_items WHERE lexeme_id = ANY($1::bigint[])"

    ENTRIES = "SELECT kind, text FROM lexemes WHERE id = ANY($1::bigint[])"

    TWINS = %w[word collocation].freeze

    LEFT = "SELECT DISTINCT kind, text FROM lexemes WHERE text = ANY($1::text[])"

    module_function

    def decks_holding(connection, ids)
      return [] if ids.empty?

      connection.exec_params(DECKS_HOLDING, [array(ids)]).column_values(0).map(&:to_i)
    end

    def entries(connection, ids)
      return [] if ids.empty?

      connection.exec_params(ENTRIES, [array(ids)]).values.map { |kind, text| [Lexeme.kinds.key(kind.to_i), text] }
    end

    def tidy(connection, decks:, entries:)
      connection.exec_params(RECOUNT_DECKS, [array(decks)]) if decks.any?
      gone = forgotten(connection, entries)
      return if gone.empty?

      connection.exec_params(FORGET_IN_SNAPSHOTS, [array(gone.map { |kind, text| "#{kind}#{SEPARATOR}#{text}" })])
    end

    def forgotten(connection, entries)
      return [] if entries.empty?

      left = connection
        .exec_params(LEFT, [array(entries.map(&:last).uniq)])
        .values
        .to_set { |kind, text| [Lexeme.kinds.key(kind.to_i), text] }
      entries.reject { |kind, text| kinds_for(kind).any? { |candidate| left.include?([candidate, text]) } }
    end

    def kinds_for(kind) = TWINS.include?(kind) ? TWINS : [kind]

    def array(values) = PG::TextEncoder::Array.new.encode(values)
  end
end
