# frozen_string_literal: true

class CreateExerciseAnswers < ActiveRecord::Migration[8.1]
  def change
    create_table("exercise_answers") do |t|
      t.references("user", null: false, index: false, foreign_key: {on_delete: :cascade})
      t.integer("source", null: false)
      t.string("slug", null: false)
      t.string("task", null: false)
      t.boolean("correct", null: false, default: false)
      t.datetime("answered_at", null: false)
    end

    add_index("exercise_answers", %w[user_id source slug task], unique: true)
  end
end
