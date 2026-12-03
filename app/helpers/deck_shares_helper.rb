# frozen_string_literal: true

module DeckSharesHelper
  def sharer_name(share) = share.user.name.to_s.split.first.presence || t("common.someone")

  def shared_meaning(lexeme)
    value = lexeme.meanings.to_h[Locales.key]
    value.is_a?(Array) ? value.join("; ") : value.presence
  end

  def share_offer(share)
    t(share.kind_group? ? "shares.offer_group" : "shares.offer_deck", name: sharer_name(share))
  end

  def share_size(share)
    if share.kind_group?
      t("groups.decks_count", count: share.collection_group&.collections_count || share.decks_count)
    else
      t("shares.cards_count", count: share.collection&.items_count || share.cards_count)
    end
  end
end
