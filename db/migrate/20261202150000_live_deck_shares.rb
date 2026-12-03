# frozen_string_literal: true

class LiveDeckShares < ActiveRecord::Migration[8.1]
  def change
    change_table("deck_shares", bulk: true) do |t|
      t.references(
        "collection",
        foreign_key: {on_delete: :nullify},
        index: {unique: true, where: "revoked_at IS NULL", name: "index_deck_shares_on_live_collection"}
      )
      t.references(
        "collection_group",
        foreign_key: {on_delete: :nullify},
        index: {unique: true, where: "revoked_at IS NULL", name: "index_deck_shares_on_live_collection_group"}
      )
    end

    create_table("deck_share_acceptances") do |t|
      t.references("deck_share", null: false, index: false, foreign_key: {on_delete: :cascade})
      t.references("user", null: false, foreign_key: {on_delete: :cascade})
      t.references("collection", foreign_key: {on_delete: :nullify}, index: {where: "collection_id IS NOT NULL"})
      t.references(
        "collection_group",
        foreign_key: {on_delete: :nullify},
        index: {where: "collection_group_id IS NOT NULL"}
      )
      t.timestamps
      t.index(%w[deck_share_id user_id], unique: true)
    end
  end
end
