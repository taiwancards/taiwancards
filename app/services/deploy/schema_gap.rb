# frozen_string_literal: true

require "pg"

module Deploy
  class SchemaGap
    COLUMNS_SQL = <<~SQL
      SELECT c.relname AS table_name, a.attname AS name, format_type(a.atttypid, a.atttypmod) AS type,
             a.attnotnull AND NOT a.atthasdef AND a.attidentity = '' AS required, a.attgenerated <> '' AS generated
      FROM pg_attribute a JOIN pg_class c ON c.oid = a.attrelid
      WHERE c.relnamespace = current_schema()::regnamespace AND c.relkind IN ('r', 'p')
        AND a.attnum > 0 AND NOT a.attisdropped
      ORDER BY c.relname, a.attnum
    SQL
      .squish
    VERSIONS_SQL = "SELECT version FROM schema_migrations"

    def self.from_env
      mirror = PG.connect(ENV.fetch("MIRROR_DATABASE_URL"))
      prod = PG.connect(ENV.fetch("PROD_DATABASE_URL"))
      new(mirror:, prod:).state
    ensure
      mirror&.close
      prod&.close
    end

    def initialize(mirror:, prod:)
      @mirror = mirror
      @prod = prod
    end

    def state
      return :same if content(ours) == content(theirs)
      return :stale if (versions(@mirror) - versions(@prod)).empty?

      additive? ? :ahead : :conflict
    end

    private

    def ours = @ours ||= tables(@mirror)

    def theirs = @theirs ||= tables(@prod)

    def tables(connection) = connection.exec(COLUMNS_SQL).to_a.group_by { |column| column["table_name"] }

    def versions(connection) = connection.exec(VERSIONS_SQL).column_values(0)

    def content(tables)
      ContentTables.names.index_with do |name|
        tables.fetch(name, []).reject { |column| column["generated"] == "t" }.pluck("name", "type")
      end
    end

    def additive?
      theirs.all? do |name, columns|
        next false unless ours.key?(name)

        known = columns.pluck("name", "type")
        added = ours[name].reject { |column| known.include?(column.values_at("name", "type")) }
        (known - ours[name].pluck("name", "type")).empty? && added.none? { |column| column["required"] == "t" }
      end
    end
  end
end
