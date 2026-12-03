# frozen_string_literal: true

module Decks
  class Sharing
    class << self
      def publish_deck(collection, user:)
        publish(collection, user:, kind: :deck)
      end

      def publish_group(group, user:)
        publish(group, user:, kind: :group)
      end

      private

      def publish(source, user:, kind:)
        existing = DeckShare.current_for(source)
        return existing.tap(&:sync_name!) if existing

        DeckShare.create!(
          :user => user,
          :kind => kind,
          :name => source.name,
          DeckShare.source_column(source) => source.id
        )
      rescue ActiveRecord::RecordNotUnique
        DeckShare.current_for(source)
      end
    end
  end
end
