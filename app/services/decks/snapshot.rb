# frozen_string_literal: true

module Decks
  class Snapshot
    VERSION = 1
    MAX_DECKS = 50

    class << self
      def of_deck(collection)
        {"v" => VERSION, "decks" => payloads([collection])}
      end

      def of_group(group)
        decks = group
          .collections
          .order(Arel.sql("collection_group_items.position"))
          .limit(MAX_DECKS)
          .to_a
        {"v" => VERSION, "group" => group.name, "decks" => payloads(decks)}
      end

      def cards_in(payload)
        Array(payload["decks"]).sum { |deck| Array(deck["items"]).size }
      end

      private

      def payloads(collections)
        items = rows(collections.map(&:id))
        collections.map { |collection| deck_payload(collection, items.fetch(collection.id, [])) }
      end

      def deck_payload(collection, items)
        study = collection.study_settings
        {
          "name" => collection.name,
          "facets" => study.facets,
          "scope" => study.scope,
          "examples" => study.examples?,
          "items" => items.first(Collection::MAX_ITEMS)
        }
      end

      def rows(collection_ids)
        return {} if collection_ids.empty?

        CollectionItem
          .where(collection_id: collection_ids)
          .joins(:lexeme)
          .order(:collection_id, :position)
          .pluck(:collection_id, "lexemes.kind", "lexemes.text")
          .group_by(&:first)
          .transform_values { |list| list.map { |_, kind, text| [kind.to_s, text] } }
      end
    end
  end
end
