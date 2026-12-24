# frozen_string_literal: true

module Collections
  class StudyUnits
    CAP = Collection::MAX_ITEMS * 2
    CHARACTER = Lexeme.kinds.fetch("character")

    def initialize(collection, scope: collection.study_settings.scope)
      @collection = collection
      @scope = scope
    end

    def ids
      @ids ||= cards_only? ? ordered_ids : resolved
    end

    def window(offset:, limit:)
      return ordered_ids(limit:, offset:) if cards_only?

      ids.drop(offset).first(limit)
    end

    def count = cards_only? && @collection.desk? ? @collection.items_count : ids.size

    def derivable?
      LexemeLink
        .joins(:child)
        .where(parent_id: word_card_ids, lexemes: {kind: CHARACTER})
        .exists?
    end

    private

    def items
      return @collection.collection_items if @collection.desk?

      @collection.collection_items.where(lexeme_id: Lexeme.unprompted.select(:id))
    end

    def ordered_ids(limit: nil, offset: nil) = items.limit(limit).offset(offset).pluck(:lexeme_id)

    def cards_only? = @scope == StudySettings::DEFAULT_SCOPE

    def word_card_ids
      CollectionItem
        .where(collection_id: @collection.id)
        .joins(:lexeme)
        .where
        .not(lexemes: {kind: CHARACTER})
        .select(:lexeme_id)
    end

    def resolved
      cards = items
        .joins(:lexeme)
        .pluck(:lexeme_id, Arel.sql("lexemes.kind = #{CHARACTER}"))
      parts = components_of(cards.reject(&:last).map(&:first))

      cards
        .flat_map { |id, character| own(id, character) + parts.fetch(id, []) }
        .uniq
        .first(CAP)
    end

    def own(id, character) = (character || @scope != StudySettings::CHARACTERS_ONLY) ? [id] : []

    def components_of(parent_ids)
      return {} if parent_ids.empty?

      LexemeLink
        .joins(:child)
        .where(parent_id: parent_ids, lexemes: {kind: CHARACTER})
        .order(:parent_id, :position)
        .pluck(:parent_id, :child_id)
        .group_by(&:first)
        .transform_values { |pairs| pairs.map(&:last) }
    end
  end
end
