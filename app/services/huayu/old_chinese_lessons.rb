# frozen_string_literal: true

module Huayu
  class OldChineseLessons
    extend LessonData

    DATA = JsonData.new("huayu/old_chinese_lessons.json", default: {}, watch: true)
    CERTAINTY = %w[agreed disputed unknown].freeze

    Find = Data.define(:name, :date, :place, :holder, :number) do
      def facts = to_h.except(:name).compact
    end

    Sign = Data.define(:id, :text, :reads, :zhuyin, :pinyin, :ru, :glyph, :note, :sure) do
      def disputed? = sure != "agreed"
    end

    Other = Data.define(:ru, :why)

    Line = Data.define(:signs, :modern, :ru, :other) do
      def text = signs.map(&:text).join
    end

    Part = Data.define(:zh, :ru, :lines)
    Form = Data.define(:era, :glyph)
    Ladder = Data.define(:text, :ru, :forms, :story)
    Rhyme = Data.define(:words, :now, :old, :system, :note)
    Example = Data.define(:zh, :pinyin, :ru, :source)
    Rule = Data.define(:title, :formula, :body, :examples, :wenyan, :now)

    Lesson = Data.define(
      :id,
      :slug,
      :zh,
      :title,
      :lede,
      :era,
      :material,
      :object,
      :about,
      :parts,
      :lines,
      :script,
      :rhymes,
      :grammar,
      :tasks
    ) do
      def to_param = slug
      def signs = lines.flat_map(&:signs)
      def pictured? = signs.any?(&:glyph)
      def part_at(index) = parts.find { |part| part.lines.include?(index) }
    end

    class << self
      private

      def build(raw)
        rows = Array(raw["lessons"]).map { |row| build_lesson(row) }.freeze
        {lessons: rows, by_slug: slug_index(rows)}
      end

      def record(type, row) = type.new(**type.members.index_with { |name| row[name.to_s] })

      def records(type, rows) = Array(rows).map { |row| record(type, row) }

      def build_lesson(row)
        record(Lesson, row).with(
          object: (record(Find, row["object"]) if row["object"]),
          parts: records(Part, row["parts"]),
          lines: row["lines"].map { |line| build_line(line) },
          script: row["script"].map { |ladder| record(Ladder, ladder).with(forms: records(Form, ladder["forms"])) },
          rhymes: records(Rhyme, row["rhymes"]),
          grammar: row["grammar"].map { |rule| record(Rule, rule).with(examples: records(Example, rule["examples"])) },
          tasks: records(WenyanLessons::Task, row["tasks"])
        )
      end

      def build_line(row)
        record(Line, row).with(
          signs: records(Sign, row["signs"]),
          other: (record(Other, row["other"]) if row["other"])
        )
      end
    end
  end
end
