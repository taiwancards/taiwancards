# frozen_string_literal: true

module Huayu
  class PlaceTrust
    SUFFIXES = %w[
      車站
      國小
      國中
      高中
      大學
      水庫
      步道
      夜市
      老街
      瀑布
      溫泉
      漁港
      大道
      大橋
      新村
      公路
      里
      村
      路
      街
      巷
      溪
      橋
      宮
      寺
      廟
      山
      嶺
      湖
      島
      港
    ]
      .freeze
    SHAPE = /\A\p{Han}{3,12}\z/
    COUNTED = /\A[〇零一二三四五六七八九十百千萬兩半幾]+\p{Han}{0,2}\z/
    ENDINGS = SUFFIXES.to_set { |suffix| suffix[-1] }.freeze
    KNOWN_STEM = Hash.new("page").merge("road" => "free", "village" => "cued").freeze

    def initialize(words:, blocked:, places:)
      @words = words
      @blocked = blocked
      @places = places
    end

    def call(name, kind)
      return "page" if !name.match?(SHAPE) || owned?(name)
      return kind == "village" ? "chained" : "page" if name.match?(COUNTED)

      suffix = SUFFIXES.find { |candidate| name.end_with?(candidate) }
      return "page" if suffix.nil?

      stem = name.delete_suffix(suffix)
      return "page" if stem.length < 2 || word_tail?(name, suffix)

      ordinary?(stem) ? KNOWN_STEM[kind] : "free"
    end

    private

    def owned?(name) = @words.include?(name) || @blocked.include?(name)

    def ordinary?(text) = @words.include?(text) && !@places.include?(text)

    def word_tail?(name, suffix)
      (1..(name.length - 2)).any? do |start|
        tail = name[start..]
        tail != suffix && !SUFFIXES.include?(tail) && ordinary?(tail)
      end
    end
  end
end
