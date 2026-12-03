# frozen_string_literal: true

class DeckShareAcceptance < ApplicationRecord
  belongs_to :deck_share
  belongs_to :user
  belongs_to :collection, optional: true
  belongs_to :collection_group, optional: true

  def copy = collection || collection_group
end
