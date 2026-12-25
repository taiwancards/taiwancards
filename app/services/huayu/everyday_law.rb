# frozen_string_literal: true

module Huayu
  class EverydayLaw
    DATA = JsonData.new("huayu/laws.json", default: {"source" => {}, "articles" => [], "forms" => [], "phones" => []})
    LINK = "https://law.moj.gov.tw/LawClass/LawSingle.aspx?pcode=%s&flno=%s"
    TOPICS = {
      "work" => %w[work],
      "housing" => %w[renting],
      "residence" => %w[residence nationality],
      "rights" => %w[police_court discrimination privacy],
      "street" => %w[transport public_places],
      "family" => %w[family health],
      "money" => %w[shopping money]
    }.freeze

    Article = Data.define(
      :slug,
      :situation,
      :law,
      :english,
      :pcode,
      :number,
      :amended_on,
      :lines,
      :meanings,
      :words,
      :aliases
    ) do
      def meaning(locale = I18n.locale) = Locales.pick(meanings, locale)

      def about?(text) = words.include?(text) || aliases.include?(text)

      def url = format(LINK, pcode, number)
    end

    Form = Data.define(:term, :example, :law, :number, :meanings) do
      def meaning(locale = I18n.locale) = Locales.pick(meanings, locale)
    end

    Phone = Data.define(:number, :name, :meanings) do
      def meaning(locale = I18n.locale) = Locales.pick(meanings, locale)
    end

    class << self
      def topics = TOPICS.keys

      def articles
        raw["articles"].map do |row|
          Article.new(
            slug: row["slug"],
            situation: row["situation"],
            law: row["law"],
            english: row["law_en"],
            pcode: row["pcode"],
            number: row["article"],
            amended_on: Date.iso8601(row["amended_on"]),
            lines: row["text"].flat_map { |part| part.split("\n") },
            meanings: row["meaning"],
            words: row["words"],
            aliases: row["aliases"]
          )
        end
      end

      def by_topic
        grouped = articles.group_by(&:situation)
        TOPICS
          .transform_values { |situations| situations.flat_map { |name| grouped.fetch(name, []) } }
          .reject { |_, rows| rows.empty? }
      end

      def in_topic(topic) = by_topic.fetch(topic, [])

      def forms
        raw["forms"].map do |row|
          Form.new(
            term: row["term"],
            example: row["example"],
            law: row["law"],
            number: row["article"],
            meanings: row["meaning"]
          )
        end
      end

      def phones
        raw["phones"].map { |row| Phone.new(number: row["number"], name: row["name"], meanings: row["meaning"]) }
      end

      def updated_on = raw.dig("source", "updated_on")&.then { |day| Date.iso8601(day) }

      private

      def raw = DATA.value
    end
  end
end
