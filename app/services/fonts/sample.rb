# frozen_string_literal: true

module Fonts
  module Sample
    LINES = [
      ["今天天氣很好，", "ㄐㄧㄣ ㄊㄧㄢ ㄊㄧㄢ ㄑㄧˋ ㄏㄣˇ ㄏㄠˇ"],
      ["我想去臺南", "ㄨㄛˇ ㄒㄧㄤˇ ㄑㄩˋ ㄊㄞˊ ㄋㄢˊ"],
      ["吃牛肉湯。", "ㄔ ㄋㄧㄡˊ ㄖㄡˋ ㄊㄤ"]
    ].freeze
    DIRECTORY = Rails.root.join("app/assets/han_samples")

    module_function

    def text = LINES.map(&:first).join

    def characters(typeface)
      (LINES.map { |han, zhuyin| typeface.zhuyin ? han + zhuyin : han }.join + typeface.name)
        .chars
        .uniq
    end
  end
end
