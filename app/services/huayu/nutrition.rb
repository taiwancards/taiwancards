# frozen_string_literal: true

module Huayu
  class Nutrition
    DATA = JsonData.new("huayu/nutrition.json", default: {"words" => {}, "tables" => {}, "market" => []})
    VALUES = %w[kcal protein fat carbs sugar sodium].freeze
    TABLES = {"drinks" => "drinks", "food" => "dishes"}.freeze
    TOPICS = {
      "drinks" => %w[
        茶
        茶葉
        飲料
        飲料店
        手搖飲
        手搖杯
        果汁
        糖
        糖分
        甜度
        全糖
        少糖
        半糖
        微糖
        無糖
        熱量
        卡路里
      ],
      "food" => %w[小吃 夜市 便當 營養 熱量 卡路里]
    }.freeze

    Row = Data.define(:name, :word, :state, :values) do
      def value(key) = values[key]
    end

    class << self
      def for(word)
        found = DATA.value["words"][word]
        row(found) if found
      end

      def table(area)
        DATA.value["tables"].fetch(TABLES[area], []).map { |part|
          [part["group"], part["rows"].map { |found| row(found) }]
        }
      end

      def market
        DATA.value["market"].group_by { |pair| pair["standard"] }.transform_values { |rows|
          rows.pluck("market")
        }
      end

      private

      def row(found)
        Row.new(
          name: found["name"],
          word: found["word"],
          state: found["state"],
          values: found.slice(*VALUES)
        )
      end
    end
  end
end
