# frozen_string_literal: true

class AddContentToTextbookLessons < ActiveRecord::Migration[8.1]
  def change
    add_column("textbook_lessons", "content", :jsonb, null: false, default: {})
  end
end
