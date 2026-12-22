# frozen_string_literal: true

module Graded
  class Library
    DIR = "huayu/reader"
    SERIES = %w[taiwan].freeze

    Note = Data.define(:zh, :names, :quiz) do
      def initialize(zh:, names:, quiz: true) = super

      def name(locale) = Locales.pick(names, locale)
    end

    Line = Data.define(:zh, :names, :grammar) do
      def name(locale) = Locales.pick(names, locale)

      def grammar_lessons = grammar.filter_map { |slug| Huayu::GrammarLessons.find(slug) }
    end

    Text = Data.define(:id, :tier, :series, :topic, :titles, :lines, :notes) do
      def initialize(series: nil, **) = super

      def group = series || tier

      def title(locale) = Locales.pick(titles, locale)

      def zh = titles["zh"]

      def body = lines.map(&:zh).join

      def sentences = lines.size

      def length = body.length

      def note_for(word) = notes.find { |note| note.zh == word }
    end

    class << self
      def tiers = Levels.ids.select { |id| texts(id).any? }

      def series = SERIES.select { |id| texts(id).any? }

      def groups = tiers + series

      def texts(group) = payload[group.to_s] || []

      def find(group, id) = texts(group).find { |text| text.id == id.to_s }

      def all = groups.flat_map { |id| texts(id) }

      def following(text)
        shelf = text.series ? texts(text.series) : tiers.flat_map { |id| texts(id) }
        position = shelf.index(text)
        position && shelf[position + 1]
      end

      def reset! = @payload = nil

      private

      def payload
        @payload ||= [*Levels.ids, *SERIES].index_with { |id| read(id) }
      end

      def read(group)
        path = AppData.path("#{DIR}/#{group}.json")
        return [] unless path.exist?

        JSON.parse(path.read).fetch("texts", []).map { |raw| build(group, raw) }
      end

      def build_line(raw)
        Line.new(zh: raw.fetch("zh"), names: raw.slice(*Locales::STORED), grammar: Array(raw["grammar"]).freeze)
      end

      def build(group, raw)
        series = group if SERIES.include?(group)

        Text.new(
          id: raw.fetch("id"),
          tier: series ? raw.fetch("tier") : group,
          series: series,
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
