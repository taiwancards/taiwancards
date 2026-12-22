# frozen_string_literal: true

class MapSchoolGradesOntoLevelIndex < ActiveRecord::Migration[8.1]
  TOCFL = <<~SQL
    CASE data->>'tocfl_level'
      WHEN 'Novice1' THEN 1 WHEN 'Novice2' THEN 2 WHEN 'A1' THEN 3 WHEN 'A2' THEN 4
      WHEN 'B1' THEN 5 WHEN 'B2' THEN 6 WHEN 'C' THEN 7
    END
  SQL
    .squish

  GRAMMAR = 7

  MAPPED = <<~SQL
    COALESCE(
      #{TOCFL},
      CASE
        WHEN kind = #{GRAMMAR} THEN CASE WHEN data->>'tbcl_grade' ~ '^-?[0-9]+$' THEN (data->>'tbcl_grade')::int END
        ELSE CASE data->>'tbcl_grade'
          WHEN '1' THEN 2 WHEN '2' THEN 3 WHEN '3' THEN 4 WHEN '4' THEN 5
          WHEN '5' THEN 6 WHEN '6' THEN 7 WHEN '7' THEN 7
        END
      END
    )
  SQL
    .squish

  DIRECT = <<~SQL
    COALESCE(
      #{TOCFL},
      CASE WHEN data->>'tbcl_grade' ~ '^-?[0-9]+$' THEN (data->>'tbcl_grade')::int END
    )
  SQL
    .squish

  def up = execute("ALTER TABLE lexemes ALTER COLUMN level_index SET EXPRESSION AS (#{MAPPED})")

  def down = execute("ALTER TABLE lexemes ALTER COLUMN level_index SET EXPRESSION AS (#{DIRECT})")
end
