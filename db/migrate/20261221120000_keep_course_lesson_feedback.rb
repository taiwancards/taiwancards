# frozen_string_literal: true

class KeepCourseLessonFeedback < ActiveRecord::Migration[8.1]
  def change
    create_table("course_feedbacks") do |t|
      t.references("user", null: false, index: false, foreign_key: {on_delete: :cascade})
      t.string("slug", null: false)
      t.integer("rating", limit: 2)
      t.text("report")
      t.timestamps
    end

    add_index("course_feedbacks", %w[user_id slug], unique: true)
    add_index("course_feedbacks", "updated_at")
  end
end
