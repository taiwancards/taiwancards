# frozen_string_literal: true

require "pg"
require "digest"

module Deploy
  class ContentDiff
    BUCKET = 8192
    APPLY_BATCH = 20_000
    TEMP_BUFFERS = "256MB"

    SESSION = [
      "SET temp_buffers = '#{TEMP_BUFFERS}'",
      "SET extra_float_digits = 3",
      "SET datestyle = 'ISO, YMD'",
      "SET timezone = 'UTC'",
      "SET intervalstyle = 'postgres'",
      "SET bytea_output = 'hex'",
      "SET client_min_messages = warning",
      "SET statement_timeout = 0",
      "SET lock_timeout = '10s'"
    ].freeze

    COLUMNS_SQL = <<~SQL
      SELECT column_name FROM information_schema.columns
      WHERE table_schema = current_schema() AND table_name = $1 AND is_generated = 'NEVER'
      ORDER BY ordinal_position
    SQL
      .squish

    Plan = Data.define(:table, :inserts, :updates, :deletes) do
      def empty? = inserts.empty? && updates.empty? && deletes.empty?

      def summary = format("%-24s +%-7d ~%-7d -%d", table.name, inserts.length, updates.length, deletes.length)
    end

    class Mismatch < StandardError
    end

    def self.connect(url)
      connection = PG.connect(url)
      SESSION.each { |statement| connection.exec(statement) }
      connection
    end

    def initialize(source:, target:)
      @source = source
      @target = target
      @columns = {}
    end

    def columns(table)
      @columns[table.name] ||= begin
        ours = @source.exec_params(COLUMNS_SQL, [table.name]).column_values(0)
        theirs = @target.exec_params(COLUMNS_SQL, [table.name]).column_values(0)
        raise Mismatch, "#{table.name}: columns differ between the two databases" if ours != theirs
        raise Mismatch, "#{table.name}: no such table" if ours.empty?

        table.surrogate? ? ours - ["id"] : ours
      end
    end

    TIMESTAMPS = %w[created_at updated_at].freeze

    def compared(table) = columns(table) - TIMESTAMPS

    def buckets(connection, table)
      sql = <<~SQL
        SELECT #{table.bucket} / #{BUCKET} AS bucket, count(*) AS n,
               md5(string_agg(#{row_digest(table)}, '' ORDER BY #{list(table.key)})) AS digest
        FROM #{table.name} WHERE #{table.predicate} GROUP BY 1
      SQL
        .squish
      connection.exec(sql).to_h { |row|
        [row["bucket"].to_i, [row["n"].to_i, row["digest"]]]
      }
    end

    def digest(connection, table)
      Digest::MD5.hexdigest(buckets(connection, table).sort.flatten.join(","))
    end

    def plan(table)
      ours = buckets(@source, table)
      theirs = buckets(@target, table)
      changed = (ours.keys | theirs.keys).reject { |bucket| ours[bucket] == theirs[bucket] }
      return Plan.new(table:, inserts: [], updates: [], deletes: []) if changed.empty?

      mine = hashes(@source, table, changed)
      stored = hashes(@target, table, changed)
      shared = mine.keys & stored.keys

      Plan.new(
        table:,
        inserts: mine.keys - stored.keys,
        updates: shared.reject { |key| mine[key] == stored[key] },
        deletes: stored.keys - mine.keys
      )
    end

    def detach(plans)
      gone = {}
      plans.map do |plan|
        table = plan.table
        doomed = plan.deletes | referencing(table, gone)
        gone[table.name] = doomed.flatten if table.sequenced?
        moved = doomed - plan.deletes
        next plan if moved.empty?

        plan.with(inserts: plan.inserts | moved, updates: plan.updates - moved, deletes: doomed)
      end
    end

    def apply(plan)
      table = plan.table
      deleted = delete(table, plan.deletes)
      inserted, updated = upsert(table, plan.updates + plan.inserts)
      {inserted:, updated:, deleted:}
    end

    def delete(table, keys)
      return 0 if keys.empty?

      keys.each_slice(APPLY_BATCH).sum do |slice|
        stage_keys(@target, table, slice)
        deleted = @target
          .exec("DELETE FROM #{table.name} t USING content_keys k WHERE #{join(table, "t", "k")}")
          .cmd_tuples
        @target.exec("DROP TABLE content_keys")
        deleted
      end
    end

    def verify!(table)
      return if buckets(@source, table) == buckets(@target, table)

      raise Mismatch, "#{table.name}: the two databases still differ after the push"
    end

    def copy_sequences(tables = ContentTables::ORDERED)
      tables.select(&:sequenced?).each do |table|
        from = sequence(@source, table)
        to = sequence(@target, table)
        next if from.nil? || to.nil?

        state = @source.exec("SELECT last_value, is_called FROM #{from}").first
        @target.exec_params("SELECT setval($1, $2, $3)", [to, state["last_value"], state["is_called"] == "t"])
      end
    end

    private

    def upsert(table, keys)
      return [0, 0] if keys.empty?

      names = list(columns(table))
      stage_keys(@target, table, keys, name: "content_plan")
      @target.exec("CREATE TEMP TABLE content_patch AS SELECT #{names} FROM #{table.name} WITH NO DATA")
      parked = []

      counts = keys.each_slice(APPLY_BATCH).map do |slice|
        @target.exec("TRUNCATE content_patch")
        stream(table, slice)
        updated = update(table, parked)
        inserted = insert(table, names)
        @target.exec("DELETE FROM content_plan k USING content_patch p WHERE #{join(table, "k", "p")}")
        [inserted, updated]
      end

      @target.exec("DROP TABLE content_patch")
      @target.exec("DROP TABLE content_plan")
      counts.transpose.map(&:sum)
    end

    def insert(table, names)
      @target
        .exec(
          <<~SQL
            INSERT INTO #{table.name} (#{names}) SELECT #{names} FROM content_patch p
            WHERE NOT EXISTS (SELECT 1 FROM #{table.name} t WHERE #{join(table, "t", "p")})
          SQL
            .squish
        )
        .cmd_tuples
    end

    def stream(table, keys)
      stage_keys(@source, table, keys)
      names = list(columns(table))
      selected = qualified(columns(table), "t")
      matched = join(table, "t", "k")
      query = "SELECT #{selected} FROM #{table.name} t JOIN content_keys k ON #{matched}"

      @target.copy_data("COPY content_patch (#{names}) FROM STDIN") do
        @source.copy_data("COPY (#{query}) TO STDOUT") do
          while (chunk = @source.get_copy_data)
            @target.put_copy_data(chunk)
          end
        end
      end

      @source.exec("DROP TABLE content_keys")
    end

    def update(table, parked)
      assignments = (columns(table) - table.key).map { |name| "#{name} = p.#{name}" }.join(", ")
      return 0 if assignments.empty?

      changed = "#{row_digest(table, "t")} IS DISTINCT FROM #{row_digest(table, "p")}"
      matched = join(table, "t", "p")
      sql = "UPDATE #{table.name} t SET #{assignments} FROM content_patch p WHERE #{matched} AND #{changed}"

      begin
        @target.exec("SAVEPOINT content_update")
        count = @target.exec(sql).cmd_tuples
        @target.exec("RELEASE SAVEPOINT content_update")
        count
      rescue PG::UniqueViolation => e
        @target.exec("ROLLBACK TO SAVEPOINT content_update")
        index = e.result.error_field(PG::PG_DIAG_CONSTRAINT_NAME)
        raise Mismatch, "#{table.name}: #{e.message.lines.first.strip}" if index.nil? || parked.include?(index)

        park(table, index)
        parked << index
        retry
      end
    end

    PARKING = {
      "integer" => -> (column) { "-(#{column}) - 1" },
      "bigint" => -> (column) { "-(#{column}) - 1" },
      "smallint" => -> (column) { "-(#{column}) - 1" },
      "text" => -> (column) { "chr(1) || #{column}" },
      "character varying" => -> (column) { "chr(1) || #{column}" }
    }.freeze
    private_constant :PARKING

    INDEX_COLUMNS_SQL = <<~SQL
      SELECT a.attname, format_type(a.atttypid, a.atttypmod)
      FROM pg_index i
      JOIN pg_class c ON c.oid = i.indexrelid
      JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey)
      WHERE c.relname = $1
      ORDER BY array_position(i.indkey, a.attnum)
    SQL
      .squish
    private_constant :INDEX_COLUMNS_SQL

    FOREIGN_COLUMNS_SQL = <<~SQL
      SELECT a.attname
      FROM pg_constraint c
      JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY(c.conkey)
      WHERE c.contype = 'f' AND c.conrelid = $1::regclass
    SQL
      .squish
    private_constant :FOREIGN_COLUMNS_SQL

    REFERENCES_SQL = <<~SQL
      SELECT a.attname, p.relname
      FROM pg_constraint c
      JOIN pg_class p ON p.oid = c.confrelid
      JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
      WHERE c.contype = 'f' AND c.conrelid = $1::regclass AND cardinality(c.conkey) = 1
      ORDER BY a.attname
    SQL
      .squish
    private_constant :REFERENCES_SQL

    def referencing(table, gone)
      @target.exec_params(REFERENCES_SQL, [table.name]).values.flat_map do |column, parent|
        ids = gone[parent]
        next [] if ids.blank?

        sql = "SELECT #{list(table.key)} FROM #{table.name} WHERE #{table.predicate} AND #{column} = ANY($1::bigint[])"
        @target.exec_params(sql, ["{#{ids.join(",")}}"]).values.map { |row| row.map(&:to_i) }
      end
    end

    def park(table, index)
      fixed = @target.exec_params(FOREIGN_COLUMNS_SQL, [table.name]).column_values(0) + table.key
      column, type = @target.exec_params(INDEX_COLUMNS_SQL, [index]).values.find do |name, kind|
        PARKING.key?(kind) && fixed.exclude?(name)
      end

      raise Mismatch, "#{table.name}: rows collide on #{index} and no column of it can be parked" if column.nil?

      if PARKING[type] != PARKING["text"]
        floor = @target
          .exec("SELECT min(t.#{column}) FROM #{table.name} t JOIN content_plan p ON #{join(table, "t", "p")}")
          .getvalue(0, 0)
        raise Mismatch, "#{table.name}: #{column} holds negative values, so it cannot be parked" if floor.to_i.negative?
      end

      parked = PARKING.fetch(type).call("t.#{column}")
      matched = join(table, "t", "p")
      @target.exec("UPDATE #{table.name} t SET #{column} = #{parked} FROM content_plan p WHERE #{matched}")
    end

    def hashes(connection, table, buckets)
      sql = <<~SQL
        SELECT #{list(table.key)}, #{row_digest(table)} AS digest
        FROM #{table.name} WHERE #{table.predicate} AND #{table.bucket} / #{BUCKET} = ANY($1::bigint[])
      SQL
        .squish
      width = table.key.length
      connection.exec_params(sql, ["{#{buckets.join(",")}}"]).values.to_h do |row|
        [row.first(width).map(&:to_i), row.last]
      end
    end

    def stage_keys(connection, table, keys, name: "content_keys")
      declarations = table.key.map { |column| "#{column} bigint" }.join(", ")
      connection.exec("DROP TABLE IF EXISTS #{name}")
      connection.exec("CREATE TEMP TABLE #{name} (#{declarations})")
      connection.copy_data("COPY #{name} (#{list(table.key)}) FROM STDIN") do
        keys.each { |key| connection.put_copy_data("#{key.join("\t")}\n") }
      end
    end

    def sequence(connection, table)
      connection.exec_params("SELECT pg_get_serial_sequence($1, 'id')", [table.name]).getvalue(0, 0)
    end

    def row_digest(table, prefix = nil)
      names = prefix ? qualified(compared(table), prefix) : list(compared(table))
      "md5(jsonb_build_array(#{names})::text)"
    end

    def join(table, left, right) = table.key.map { |name| "#{left}.#{name} = #{right}.#{name}" }.join(" AND ")

    def list(names) = names.join(", ")

    def qualified(names, prefix) = names.map { |name| "#{prefix}.#{name}" }.join(", ")
  end
end
