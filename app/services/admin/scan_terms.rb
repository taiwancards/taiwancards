# frozen_string_literal: true

module Admin
  class ScanTerms
    WINDOWS = [7, 30, 90].freeze
    LIMIT = 200
    TSV_COLUMNS = %w[text kind scans learners example].freeze
    DEFAULT_WINDOW = 30

    Candidate = Data.define(:text, :kind, :scans, :learners, :example)
    Term = Data.define(:text, :count, :scans, :learners)

    def self.window(value)
      return if value.to_s == "all"

      value.to_i.positive? ? value.to_i : DEFAULT_WINDOW
    end

    def initialize(days:, now: Time.current)
      @since = days && (now.in_time_zone(Time.zone_default).to_date - (days - 1)).beginning_of_day
    end

    def candidates(limit: LIMIT)
      rows(
        <<~SQL.squish,
          SELECT found.key AS text,
            STRING_AGG(DISTINCT found.kind, ',' ORDER BY found.kind) AS kind,
            COUNT(DISTINCT scans.id) AS scans,
            COUNT(DISTINCT scans.user_id) AS learners,
            (ARRAY_AGG(found.value->>'example' ORDER BY scans.created_at DESC, scans.id DESC))[1] AS example
          FROM scans
          CROSS JOIN LATERAL (
            SELECT key, value, 'run' AS kind FROM JSONB_EACH(scans.terms->'runs')
            UNION ALL
            SELECT key, value, 'unknown' AS kind FROM JSONB_EACH(scans.terms->'unknown')
          ) AS found
          WHERE #{window_condition}
            AND NOT EXISTS (
              SELECT 1 FROM lexemes WHERE lexemes.text = found.key AND lexemes.kind <> #{Lexeme.kinds.fetch("sentence")}
            )
          GROUP BY found.key
          ORDER BY scans DESC, learners DESC, found.key
          LIMIT :limit
        SQL
        limit
      )
        .map { |row| Candidate.new(**row.symbolize_keys) }
    end

    def words(limit: LIMIT) = counted("words", limit)

    def characters(limit: LIMIT) = counted("characters", limit)

    def candidates_tsv(limit: nil)
      lines = candidates(limit:).map { |row| TSV_COLUMNS.map { |column| cell(row.public_send(column)) }.join("\t") }
      "#{[TSV_COLUMNS.join("\t"), *lines].join("\n")}\n"
    end

    private

    def counted(list, limit)
      rows(
        <<~SQL.squish,
          SELECT found.key AS text,
            SUM(found.value::integer) AS count,
            COUNT(DISTINCT scans.id) AS scans,
            COUNT(DISTINCT scans.user_id) AS learners
          FROM scans
          CROSS JOIN LATERAL JSONB_EACH_TEXT(scans.terms->'#{list}') AS found
          WHERE #{window_condition}
          GROUP BY found.key
          ORDER BY count DESC, scans DESC, found.key
          LIMIT :limit
        SQL
        limit
      )
        .map { |row| Term.new(**row.symbolize_keys) }
    end

    def window_condition
      return "scans.terms IS NOT NULL" if @since.nil?

      ActiveRecord::Base.sanitize_sql_array(["scans.terms IS NOT NULL AND scans.created_at >= ?", @since])
    end

    def rows(sql, limit)
      Scan.connection.select_all(ActiveRecord::Base.sanitize_sql_array([sql.squish, {limit:}])).to_a
    end

    def cell(value) = value.to_s.gsub(/[\t\r\n]+/, " ")
  end
end
