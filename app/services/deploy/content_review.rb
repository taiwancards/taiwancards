# frozen_string_literal: true

require "json"

module Deploy
  class ContentReview
    GUARDED = ["translations", "readings", "parts of speech", "levels", "words added", "words removed"].freeze
    SHOWN = ["word links", "senses added", "senses removed"].freeze
    SLICE = 5_000
    NAMES = 5
    WIDTH = 60
    REJECTS = [Huayu::SentenceRejectStore, Huayu::CollocationRejectStore, Huayu::WordRejectStore].freeze

    LEXEMES = <<~SQL
      SELECT id, text, meanings, data->'readings' AS readings, readings->>'pinyin' AS pinyin,
             data->>'pos' AS pos, data->>'tocfl_level' AS tocfl, tbcl_grade AS tbcl
      FROM lexemes WHERE id = ANY($1::bigint[])
    SQL
      .squish
    SENSES = <<~SQL
      SELECT senses.id, words.text, senses.meanings, senses.gloss_zh, senses.reading
      FROM lexeme_senses senses JOIN lexemes words ON words.id = senses.lexeme_id
      WHERE senses.id = ANY($1::bigint[])
    SQL
      .squish
    LINKS = <<~SQL
      SELECT links.id, parents.text, children.text AS child, links.reading
      FROM lexeme_links links
      JOIN lexemes parents ON parents.id = links.parent_id
      JOIN lexemes children ON children.id = links.child_id
      WHERE links.id = ANY($1::bigint[])
    SQL
      .squish

    Change = Data.define(:kind, :text, :field, :before, :after, :clues) do
      def initialize(kind:, text:, field: nil, before: nil, after: nil, clues: [])
        super
      end

      def to_s = [text, field && "(#{field})", transition].compact.join(" ")

      def transition = (before || after) && "#{before.presence || "—"} → #{after.presence || "—"}"
    end

    attr_reader :changes

    def initialize(mirror:, prod:, plans:, edits:)
      @mirror = mirror
      @prod = prod
      @plans = plans.index_by { |plan| plan.table.name }
      @edits = edits
      @changes = [*lexemes, *senses, *links]
    end

    def baseline? = @edits.present?

    def unexplained
      return [] unless baseline?

      @unexplained ||= changes.select { |change|
        GUARDED.include?(change.kind) && !@edits.cover?(change.text,
                                                        change.clues) && !rejected?(change) && !cleaned?(change)
      }
    end

    def suspicious? = unexplained.any?

    def rows
      (GUARDED + SHOWN).filter_map do |kind|
        found = changes.select { |change| change.kind == kind }
        next if found.empty?

        strange = unexplained.select { |change| change.kind == kind }
        Row.new(kind:, count: texts(found), strange: texts(strange),
                examples: examples(kind, strange.presence || found))
      end
    end

    Row = Data.define(:kind, :count, :strange, :examples)

    def details
      known = unexplained.to_set
      tables = @plans.values.reject(&:empty?).map(&:summary)
      listed = changes
        .group_by(&:kind)
        .sort_by { |kind, _| (GUARDED + SHOWN).index(kind) }
        .flat_map do |kind, found|
          ["", "#{kind}: #{texts(found)}", *found.map { |change| "#{known.include?(change) ? "!" : " "} #{change}" }]
        end

      ["rows by table", *tables, *listed].join("\n")
    end

    private

    def rejected?(change) = change.kind == "words removed" && rejects.include?(change.text)

    def cleaned?(change)
      change.field == "gloss_zh" && change.after == Huayu::ConcisedMarkup.definition(change.before)
    end

    def rejects = @rejects ||= REJECTS.map(&:texts).reduce(:|)

    def texts(found) = found.map(&:text).uniq.size

    def examples(kind, found)
      return [found.first.to_s.truncate(WIDTH)] if GUARDED.first(4).include?(kind)

      found.map(&:text).uniq.first(NAMES)
    end

    def keys(table, action) = @plans[table]&.public_send(action).to_a.flatten.map(&:to_i)

    def fetch(connection, sql, ids)
      ids
        .each_slice(SLICE)
        .flat_map { |slice| connection.exec_params(sql, ["{#{slice.join(",")}}"]).to_a }
        .index_by { |row| row["id"].to_i }
    end

    def pairs(table, sql)
      ids = keys(table, :updates)
      before = fetch(@prod, sql, ids)
      after = fetch(@mirror, sql, ids)
      ids.filter_map { |id| [before[id], after[id]] if before[id] && after[id] }
    end

    def only(connection, table, action, sql) = fetch(connection, sql, keys(table, action)).values

    def lexemes
      changed = pairs("lexemes", LEXEMES).flat_map { |before, after|
        [*translations(before, after), *readings(before, after), *grades(before, after)]
      }
      added = only(@mirror, "lexemes", :inserts, LEXEMES).map { |row|
        Change.new(kind: "words added", text: row["text"])
      }
      removed = only(@prod, "lexemes", :deletes, LEXEMES).map { |row|
        Change.new(kind: "words removed", text: row["text"])
      }
      changed + added + removed
    end

    def senses
      changed = pairs("lexeme_senses", SENSES).flat_map { |before, after|
        [
          *translations(before, after),
          *differ("translations", before, after, "gloss_zh", clue: true),
          *differ("readings", before, after, "reading", clue: true)
        ]
      }
      added = only(@mirror, "lexeme_senses", :inserts, SENSES)
      removed = only(@prod, "lexeme_senses", :deletes, SENSES)
      changed +
        added.map { |row| Change.new(kind: "senses added", text: row["text"], after: row["gloss_zh"]) } +
        removed.map { |row| Change.new(kind: "senses removed", text: row["text"], before: row["gloss_zh"]) }
    end

    def links
      ours = keys("lexeme_links", :inserts) + keys("lexeme_links", :updates)
      theirs = keys("lexeme_links", :deletes) + keys("lexeme_links", :updates)
      after = children(fetch(@mirror, LINKS, ours))
      before = children(fetch(@prod, LINKS, theirs))

      (before.keys | after.keys).filter_map do |text|
        gone = before.fetch(text, []) - after.fetch(text, [])
        fresh = after.fetch(text, []) - before.fetch(text, [])
        next if gone.empty? && fresh.empty?

        Change.new(kind: "word links", text:, before: gone.join(" "), after: fresh.join(" "))
      end
    end

    def children(rows)
      rows.values.group_by { |row| row["text"] }.transform_values do |found|
        found.map { |row| [row["child"], row["reading"].presence&.then { |reading| "[#{reading}]" }].join }.uniq
      end
    end

    def translations(before, after)
      old = JSON.parse(before["meanings"] || "{}")
      fresh = JSON.parse(after["meanings"] || "{}")
      (old.keys | fresh.keys).filter_map do |field|
        next if old[field].presence == fresh[field].presence

        Change.new(
          kind: "translations",
          text: after["text"],
          field:,
          before: old[field],
          after: fresh[field],
          clues: [fresh[field].presence || old[field]]
        )
      end
    end

    def readings(before, after)
      old, fresh = [before, after].map { |row|
        listed = JSON.parse(row["readings"] || "[]").pluck("pinyin")
        [row["pinyin"], *listed].compact_blank.uniq
      }
      return [] if old == fresh

      [Change.new(kind: "readings", text: after["text"], before: old.join(", "), after: fresh.join(", "))]
    end

    def grades(before, after)
      differ("parts of speech", before, after, "pos") +
        differ("levels", before, after, "tocfl") +
        differ("levels", before, after, "tbcl")
    end

    def differ(kind, before, after, field, clue: false)
      old = before[field].presence
      fresh = after[field].presence
      return [] if old == fresh

      [
        Change.new(
          kind:,
          text: after["text"],
          field:,
          before: old,
          after: fresh,
          clues: clue ? [fresh || old] : []
        )
      ]
    end
  end
end
