# frozen_string_literal: true

class RemoveResearchRatingMarks < ActiveRecord::Migration[8.1]
  def change
    remove_column(:research_ratings, :marks, :jsonb, null: false, default: [])
  end
end
