# frozen_string_literal: true

module Huayu
  class StrokeGuide
    DATA = JsonData.new("huayu/stroke_guide.json")

    Stroke = Data.define(:text, :group, :zhuyin, :pinyin, :example, :position, :how, :confusion, :note) do
      def outlines
        line = example && StrokeData.raw(example)
        line ? JSON.parse(line).fetch("strokes") : []
      end
    end

    class << self
      def strokes = (DATA.value["strokes"] || []).map { |row| stroke(row) }

      def groups = strokes.group_by(&:group)

      private

      def stroke(row)
        Stroke.new(
          text: row["text"],
          group: row["class"],
          zhuyin: row["zhuyin"],
          pinyin: row["pinyin"],
          example: row.dig("example", "character"),
          position: row.dig("example", "stroke"),
          how: Locales.pick(row["how"]),
          confusion: Locales.pick(row["confusion"]),
          note: Locales.pick(row["note"])
        )
      end
    end
  end
end
