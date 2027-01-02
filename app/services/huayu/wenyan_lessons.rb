# frozen_string_literal: true

module Huayu
  class WenyanLessons
    extend LessonData

    DATA = JsonData.new("huayu/wenyan_lessons.json", default: {}, watch: true)

    SOURCES = {
      "教育部《重編國語辭典修訂本》" => "dictionary",
      "教育部《成語典》" => "idioms",
      "行政院《文書處理手冊》" => "handbook"
    }.freeze

    ROLES = %w[who does what where link].freeze
    SCHOOLS = %w[general vocational comprehensive].freeze

    module Told
      def self.[](*names)
        Module.new { names.each { |name| define_method(name) { Told.read(super()) } } }
      end

      def self.read(value)
        case value
        when Hash
          Locales.pick(value)
        when Array
          value.map { |item| read(item) }
        else
          value
        end
      end
    end

    Token = Data.define(:text, :id, :role, :from)
    Bridge = Data.define(:old, :new)
    Shift = Data.define(:was, :now, :definition) { prepend Told[:was, :now] }

    Piece = Data.define(:text, :id) do
      def mark? = text.match?(/\A[^\p{Han}\d○]+\z/)
      def word? = id.present?
    end

    Line = Data.define(:pieces, :bridges, :translation) do
      prepend Told[:translation]

      def text = pieces.map(&:text).join
      def words = pieces.select(&:word?)
    end

    Word = Data.define(:id, :text, :zhuyin, :pinyin, :gloss, :definition, :from, :now, :note, :shift) do
      prepend Told[:gloss, :note]
    end
    Example = Data.define(:zh, :zhuyin, :pinyin, :translation, :source) { prepend Told[:translation] }
    Rule = Data.define(:title, :formula, :body, :definition, :from, :bridge, :examples, :now) do
      prepend Told[:title, :formula, :body, :now]
    end
    Task = Data.define(:kind, :question, :zh, :options, :language, :answer, :why, :chunks, :pairs, :order) do
      prepend Told[:question, :options, :why]

      def mandarin? = language == "zh"
    end
    Quote = Data.define(:zh, :translation) { prepend Told[:translation] }
    Usage = Data.define(:zh, :translation, :examples) { prepend Told[:translation] }
    Era = Data.define(:zh, :dates, :texts, :earlier) { prepend Told[:dates] }
    Part = Data.define(:id, :title, :lede) { prepend Told[:title, :lede] }

    Lesson = Data.define(
      :id,
      :slug,
      :part,
      :zh,
      :title,
      :lede,
      :source,
      :era,
      :material,
      :letter,
      :excerpt,
      :lacks,
      :idiom,
      :teaches,
      :about,
      :lines,
      :words,
      :pauses,
      :modern,
      :usage,
      :rules,
      :tasks
    ) do
      prepend Told[:title, :lede, :excerpt, :about]

      def to_param = slug
      def about?(text) = [zh, idiom, *teaches].include?(text)
      def lacking(script) = lacks.to_h[script].to_s.chars
      def pause_lines = lines.first(pauses)
      def characters = lines.map(&:text).join.scan(/\p{Han}/)

      def new_shifts(line)
        earlier = lines.take_while { |other| !other.equal?(line) }.flat_map { |other| other.words.map(&:id) }
        (line.words.map(&:id).uniq - earlier).filter_map { |id| words[id] if words[id].shift }
      end

      def modern_words = words.values.flat_map(&:now).uniq
    end

    class << self
      def parts = payload[:parts]
      def eras = payload[:eras]
      def in_part(part) = lessons.select { |lesson| lesson.part == part.id }
      def titled(zh) = lessons.find { |lesson| lesson.zh == zh }

      private

      def build(raw)
        rows = Array(raw["lessons"]).map { |row| build_lesson(row) }.freeze
        {
          lessons: rows,
          by_slug: slug_index(rows),
          parts: Array(raw["parts"]).map { |row| record(Part, row) }.freeze,
          eras: Array(raw["eras"]).map { |row| record(Era, row) }.freeze
        }
      end

      def record(type, row) = type.new(**type.members.index_with { |name| row[name.to_s] })

      def build_lesson(row)
        record(Lesson, row).with(
          source: record(Quote, row["source"]),
          teaches: Array(row["teaches"]),
          lines: row["lines"].map { |line| build_line(line) },
          words: row["words"].to_h { |id, word|
            [id, build_word(id, word)]
          },
          pauses: row["pauses"].to_i,
          usage: (build_usage(row["usage"]) if row["usage"]),
          rules: row["grammar"].map { |rule| build_rule(rule) },
          tasks: row["tasks"].map { |task| record(Task, task) }
        )
      end

      def build_word(id, row)
        record(Word, row).with(id:, now: Array(row["now"]), shift: (record(Shift, row["shift"]) if row["shift"]))
      end

      def build_bridge(row)
        old, new = row.values_at("old", "new").map { |tokens| tokens.map { |token| record(Token, token) } }
        Bridge.new(old:, new:)
      end

      def build_line(row)
        Line.new(
          pieces: row["words"].map { |piece| Piece.new(text: piece["mark"] || piece["text"], id: piece["id"]) },
          bridges: row["phrases"].map { |phrase| build_bridge(phrase) },
          translation: row["translation"]
        )
      end

      def build_usage(row) = record(Usage, row).with(examples: row["examples"].map { |item| record(Quote, item) })

      def build_rule(row)
        record(Rule, row).with(
          bridge: build_bridge(row["bridge"]),
          examples: row["examples"].map { |item| record(Example, item) }
        )
      end
    end
  end
end
