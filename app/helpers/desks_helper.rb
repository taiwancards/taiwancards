# frozen_string_literal: true

module DesksHelper
  QUICK_ADD_VARIANTS = %w[full split toggle].freeze
  SHEET_FILTER_FROM = 8

  def default_desk
    return @default_desk if defined?(@default_desk)

    @default_desk = current_user && Collection.desks_for(current_user).recent.first
  end

  def in_default_desk?(lexeme)
    return false unless default_desk

    @default_desk_lexeme_ids ||= CollectionItem.where(collection_id: default_desk.id).pluck(:lexeme_id).to_set
    @default_desk_lexeme_ids.include?(lexeme.id)
  end

  def desks_holding(lexeme)
    Collection
      .desks_for(current_user)
      .where(id: CollectionItem.where(lexeme_id: lexeme.id).select(:collection_id))
      .recent
      .to_a
  end

  def sheet_desks(lexeme)
    held = desks_holding(lexeme)
    rest = Collection.desks_for(current_user).where.not(id: held.map(&:id)).recent.to_a
    [held, rest]
  end
end
