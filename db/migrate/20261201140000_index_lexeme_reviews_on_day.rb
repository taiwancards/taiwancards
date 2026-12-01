# frozen_string_literal: true

class IndexLexemeReviewsOnDay < ActiveRecord::Migration[8.1]
  def change
    add_index("lexeme_reviews", %w[reviewed_on user_id])
  end
end
