# frozen_string_literal: true

module Graded
  class Library
    DIR = "huayu/reader"
    STORIES = "stories"
    SERIES = %w[taiwan zhuyin].freeze

    Note = Data.define(:zh, :names, :quiz) do
      def initialize(zh:, names:, quiz: true) = super

      def name(locale) = Locales.pick(names, locale)
    end

    Line = Data.define(:zh, :names, :grammar, :words) do
      def initialize(words: [], **) = super

      def name(locale) = Locales.pick(names, locale)

      def grammar_lessons = grammar.filter_map { |slug| Huayu::GrammarLessons.find(slug) }
    end

    Text = Data.define(:id, :level, :series, :topic, :titles, :lines, :notes) do
      def initialize(series: nil, **) = super

      def group = series || level

      def zhuyin? = series == "zhuyin"

      def title(locale) = Locales.pick(titles, locale)

      def zh = titles["zh"]

      def body = lines.map(&:zh).join

      def sentences = lines.size

      def length = body.scan(/\p{Han}/).size

      def fit = Fit.new(lines.flat_map(&:words))

      def words = fit.words - Levels::NAMES

      def new_percent = (fit.new_share(Levels.find(level)) * 100).round

      def note_for(word) = notes.find { |note| note.zh == word }
    end

    class << self
      def levels = Levels.ids.select { |id| texts(id).any? }

      def series = SERIES.select { |id| texts(id).any? }

      def groups = levels + series

      def texts(group) = payload[group.to_s] || []

      def find(id) = by_id[id.to_s]

      def all = groups.flat_map { |id| texts(id) }

      def following(text) = neighbor(text, 1)

      def previous(text) = neighbor(text, -1)

      def reset! = @payload = @by_id = nil

      private

      def neighbor(text, step)
        shelf = text.series ? texts(text.series) : levels.flat_map { |id| texts(id) }
        position = shelf.index(text)
        target = position && (position + step)
        shelf[target] if target && !target.negative?
      end

      def by_id = @by_id ||= all.index_by(&:id)

      def payload
        @payload ||= read(STORIES).group_by(&:level).merge(SERIES.index_with { |id| read(id) })
      end

      def read(file)
        path = AppData.path("#{DIR}/#{file}.json")
        return [] unless path.exist?

        series = file unless file == STORIES
        JSON.parse(path.read).fetch("texts", []).map { |raw| build(series, raw) }
      end

      def build_line(raw)
        Line.new(
          zh: raw.fetch("zh"),
          names: raw.slice(*Locales::STORED),
          grammar: Array(raw["grammar"]).freeze,
          words: Array(raw["words"]).freeze
        )
      end

      def build(series, raw)
        Text.new(
          id: raw.fetch("id"),
          level: raw.fetch("level"),
          series:,
          topic: raw["topic"].to_s,
          titles: raw.fetch("title", {}),
          lines: raw.fetch("lines", []).map { |line| build_line(line) },
          notes: raw.fetch("notes", []).map { |note|
            Note.new(zh: note.fetch("zh"), names: note.slice(*Locales::STORED), quiz: note.fetch("quiz", true))
          }
        )
      end
    end
  end
end
