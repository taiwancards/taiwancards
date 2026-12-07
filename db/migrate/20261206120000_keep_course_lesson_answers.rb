# frozen_string_literal: true

class KeepCourseLessonAnswers < ActiveRecord::Migration[8.1]
  def change
    change_table("course_completions", bulk: true) do |t|
      t.jsonb("answers", default: {}, null: false)
      t.string("tab")
    end
  end
end
