# frozen_string_literal: true

class CountAnsweredCourseLessons < ActiveRecord::Migration[8.1]
  class Completion < ActiveRecord::Base
    self.table_name = "course_completions"
  end

  def up
    started = Completion.where(completed_at: nil).where.not(answers: {})
    return if started.none?

    lessons = Huayu::CourseLessons.lessons.index_by(&:slug)
    raise ActiveRecord::MigrationError, "the course data is missing" if lessons.empty?

    started.where(slug: lessons.keys).find_each { |row| count(row, lessons.fetch(row.slug)) }
  end

  def down
  end

  private

  def count(row, lesson)
    kept = row.answers.slice(*lesson.task_keys).select { |_key, right| [true, false].include?(right) }
    return unless lesson.counts?(kept)

    row.update_columns(
      score: kept.values.count(true),
      total: kept.size,
      answers: {},
      completed_at: row.updated_at
    )
  end
end
