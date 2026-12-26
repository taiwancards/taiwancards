# frozen_string_literal: true

module Graded
  class Levels
    PATH = "huayu/reader/levels.json"
    NAMES = %w[
      臺灣
      臺北
      臺南
      臺中
      臺東
      高雄
      花蓮
      宜蘭
      新竹
      基隆
      屏東
      嘉義
      淡水
      九份
      墾丁
      阿里山
      臺鐵
      捷運
      小明
      小美
      小華
      小安
      王
      李
      陳
      林
      張
      黃
      吳
      劉
      蔡
      楊
    ]
      .freeze

    SAME_WORD = {"牠" => "它", "牠們" => "它們", "祂" => "它"}.freeze
    UNLISTED = Float::INFINITY
    HAN = /\p{Han}/

    Level = Data.define(:id, :tag, :index, :words, :chars) do
      def name = "TOCFL #{tag.sub(/(?<=e)(?=\d\z)/, " ")}"
    end

    class << self
      def all = payload[:levels]

      def hardest = payload[:levels].last

      def ids = all.map(&:id)

      def find(id) = payload[:by_id][id.to_s]

      def index_of(word)
        return nil unless word.match?(HAN)
        return 0 if NAMES.include?(word)

        listed = SAME_WORD.fetch(word, word)
        payload[:words][listed] || index_of_parts(listed)
      end

      def characters = payload[:words].keys.join.chars.to_set | NAMES.join.chars

      def reset! = @payload = nil

      private

      def index_of_parts(word)
        size = word.length
        return UNLISTED if size == 1

        (1...size).map { |cut| [index_of(word[0, cut]) || 0, index_of(word[cut..]) || 0].max }.min
      end

      def payload
        @payload ||= begin
          raw = read
          levels = raw.fetch("levels", []).each_with_index.map { |level, index|
            Level.new(index:, **level.symbolize_keys.slice(:id, :tag, :words, :chars))
          }
          words = raw.fetch("words", []).each_with_index.with_object({}) { |(list, index), all|
            list.each { |word| all[word] = index }
          }
          {levels:, by_id: levels.index_by(&:id), words:}
        end
      end

      def read
        path = AppData.path(PATH)
        path.exist? ? JSON.parse(path.read) : {}
      end
    end
  end
end
