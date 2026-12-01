# frozen_string_literal: true

class ResetCourseProgress < ActiveRecord::Migration[8.1]
  COURSE_EXAM_PREFIX = "exam:"
  STARTER_PREFIX = "starter:"
  KEPT_PREFIXES = %w[tocfl:].freeze

  def up
    kept = KEPT_PREFIXES.map { |prefix| "slug LIKE #{connection.quote("#{prefix}%")}" }.join(" OR ")
    execute(
      <<~SQL
        DELETE FROM course_completions
        WHERE (
            slug LIKE #{connection.quote("#{COURSE_EXAM_PREFIX}%")}
            OR slug LIKE #{connection.quote("#{STARTER_PREFIX}%")}
            OR strpos(slug, ':') = 0
          )
          AND NOT (#{kept})
      SQL
        .squish
    )
  end

  def down = raise ActiveRecord::IrreversibleMigration
end
