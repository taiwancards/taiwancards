# frozen_string_literal: true

module Huayu
  class JapaneseStrokeOrder
    DATA = JsonData.new("huayu/ja_stroke_order.json")

    Rule = Data.define(:id, :title, :taiwan, :japan, :note, :members)
    Entry = Data.define(:text, :level, :rules, :strokes, :note)

    class << self
      def for(text)
        row = characters[text.to_s]
        row && entry(text.to_s, row)
      end

      def rules = Array(DATA.value["rules"]).map { |row| rule(row) }

      def single
        characters.filter_map { |text, row| entry(text, row) if row["note"] && row["rules"].empty? }
      end

      def any? = characters.any?

      def reset! = DATA.reset!

      private

      def characters = DATA.value.fetch("characters", {})

      def rule(row)
        Rule.new(
          id: row["id"],
          title: row["title"],
          taiwan: row["taiwan"],
          japan: row["japan"],
          note: row["note"],
          members: characters.filter_map { |text, item| text if item["rules"].include?(row["id"]) }
        )
      end

      def entry(text, row)
        Entry.new(
          text:,
          level: row["level"],
          rules: rules.select { |rule| row["rules"].include?(rule.id) },
          strokes: row["strokes"],
          note: row["note"]
        )
      end
    end
  end
end
