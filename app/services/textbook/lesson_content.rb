# frozen_string_literal: true

module Textbook
  class LessonContent
    WORD_LISTS = %w[words].freeze

    Line = Data.define(:who, :zh, :ru, :paragraph, :extra) do
      def self.from(row)
        row = row.to_h
        new(
          who: row["who"].presence,
          zh: row["zh"].to_s,
          ru: row["ru"].to_s,
          paragraph: row["p"],
          extra: row["extra"] == true
        )
      end

      def self.all(rows) = Array(rows).map { |row| from(row) }

      def extra? = extra
    end

    Note = Data.define(:zh, :ru, :extra, :examples) do
      def self.from(row)
        new(
          zh: row["zh"].to_s,
          ru: row["ru"].to_s,
          extra: row["extra"] == true,
          examples: Line.all(row["examples"])
        )
      end

      def extra? = extra
    end

    Text = Data.define(:id, :kind, :title, :lines, :notes) do
      def self.from(row)
        new(
          id: row["id"].to_s,
          kind: row["kind"].to_s,
          title: row["title"].to_s,
          lines: Line.all(row["lines"]),
          notes: Array(row["notes"]).map { |note| Note.from(note) }
        )
      end

      def paragraphs = lines.chunk_while { |line, following| line.paragraph == following.paragraph }.to_a
    end

    Section = Data.define(:kind, :title, :ru, :examples, :extra) do
      def self.from(row)
        new(
          kind: row["kind"].to_s,
          title: row["title"].presence,
          ru: row["ru"].to_s,
          examples: Line.all(row["examples"]),
          extra: row["extra"] == true
        )
      end

      def extra? = extra
    end

    GrammarPoint = Data.define(:id, :pattern, :title, :sections, :groups) do
      def self.from(row)
        new(
          id: row["id"].to_s,
          pattern: row["pattern"].to_s,
          title: row["title"].to_s,
          sections: Array(row["sections"]).map { |section| Section.from(section) },
          groups: Array(row["groups"]).map { |group| Group.from(group) }
        )
      end

      def anchor = "grammar-#{id}"
    end

    Culture = Data.define(:title, :paragraphs, :terms) do
      def self.from(row) = new(title: row["title"].to_s, paragraphs: Array(row["ru"]), terms: Line.all(row["terms"]))
    end

    ExtraWord = Data.define(:zh, :ru, :from) do
      def self.from(row) = new(zh: row["zh"].to_s, ru: row["ru"].to_s, from: row["from"].presence)
    end

    Group = Data.define(:id, :title, :source, :intro, :extra, :passage, :exercises) do
      def self.from(row)
        id = row["id"].to_s
        new(
          id:,
          title: row["title"].to_s,
          source: row["source"].presence,
          intro: row["intro"].presence,
          extra: row["extra"] == true,
          passage: Line.all(row.dig("passage", "lines")),
          exercises: Array(row["exercises"]).each_with_index.map { |exercise, index|
            Exercise.from(exercise, seed: "#{id}/#{index}")
          }
        )
      end

      def extra? = extra

      def checked = exercises.count(&:checked?)
    end

    def initialize(data)
      @data = data.to_h
    end

    def present? = @data.present?

    def objectives = Array(@data["objectives"])

    def texts = @texts ||= Array(@data["texts"]).map { |row| Text.from(row) }

    def role(who) = @data.dig("roles", who).presence || who

    def vocabulary_notes = @vocabulary_notes ||= Array(@data["vocabulary_notes"]).map { |row| Note.from(row) }

    def extra_vocabulary = @extra_vocabulary ||= Array(@data["extra_vocabulary"]).map { |row| ExtraWord.from(row) }

    def grammar = @grammar ||= Array(@data["grammar"]).map { |row| GrammarPoint.from(row) }

    def culture = @culture ||= Array(@data["culture"]).map { |row| Culture.from(row) }

    def workbook = @workbook ||= Array(@data["workbook"]).map { |row| Group.from(row) }

    def text_lines = texts.flat_map(&:lines)

    def mandarin
      found = []
      collect(@data, nil, found)
      found.concat((grammar.flat_map(&:groups) + workbook).flat_map(&:exercises).grep(Exercise::Order).map(&:sentence))
      found.map(&:strip).compact_blank.uniq
    end

    private

    def collect(node, key, found)
      case node
      when Hash
        node.each { |name, value| collect(value, name, found) }
      when Array
        node.each { |value| collect(value, key, found) }
      when String
        if key == "zh"
          found << Cloze.plain(node)
        elsif WORD_LISTS.include?(key)
          found << node
        else
          found.concat(Prose.mandarin(node))
        end
      end
    end
  end
end
