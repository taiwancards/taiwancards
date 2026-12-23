# frozen_string_literal: true

module Huayu
  class TocflPapers
    DATA = JsonData.new("huayu/tocfl_papers.json", default: {}, watch: true)
    SETS_PATH = "huayu/tocfl_sets.json"
    SETS = JsonData.new(SETS_PATH, default: {}, watch: true)

    BANDS = %w[Novice A B C].freeze
    SKILLS = %w[listening reading].freeze
    LETTERS = %w[A B C D E F].freeze

    MOCK = "mock"
    PRACTICE_KINDS = %w[real bank].freeze
    TYPES = %w[
      part1
      part2
      part3
      part4
      part5
      picture
      exchange
      conversation
      dialogue
      talk
      sentence
      gaps
      paragraph
      text
    ]
      .freeze

    Paper = Data.define(:slug, :band, :set, :level, :skill, :audio, :answers, :count, :kind, :type, :title) do
      def to_param = slug

      def mock? = kind == MOCK

      def listening? = skill == "listening"

      def numbers = (1..count).to_a

      def answer(number) = answers[number.to_s]

      def mark(given)
        numbers.count { |number| (expected = answer(number)) && given[number] == expected }
      end

      def type_name
        part = type.to_s[/\Apart(\d)\z/, 1]
        part ? I18n.t("exams.player.part", n: part) : I18n.t("exams.types.#{type}")
      end

      def label
        named = [band]
        named.push(I18n.t("exams.kinds.#{kind}"), type_name) unless mock?
        [*named, I18n.t("exams.set", number: set)].join(" · ")
      end
    end

    class << self
      def all = payload

      def published = payload.select { |paper| TocflBundles.available?(paper.slug) }

      def mocks = published.select(&:mock?)

      def find(slug) = payload.find { |paper| paper.slug == slug.to_s }

      def by_band = payload.group_by(&:band)

      def reset!
        DATA.reset!
        SETS.reset!
        remove_instance_variable(:@payload) if defined?(@payload)
        @rows = nil
      end

      private

      def payload
        rows = [DATA.value, SETS.value]
        return @payload if defined?(@payload) && @rows&.zip(rows)&.all? { |known, current| known.equal?(current) }

        @rows = rows
        @payload = [*rows.first["papers"], *rows.last["sets"]].map { |row| paper_from(row) }.freeze
      end

      def paper_from(row)
        Paper.new(
          slug: row["slug"],
          band: row["band"],
          set: row["set"].to_i,
          level: row["level"],
          skill: row["skill"],
          audio: row["audio"],
          answers: row["answers"] || {},
          count: row["count"].to_i,
          kind: row["kind"] || MOCK,
          type: row["type"],
          title: row["title"]
        )
      end
    end
  end
end
