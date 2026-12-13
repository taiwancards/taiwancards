# frozen_string_literal: true

module Research
  class Items
    Item = Data.define(:key, :text, :set, :group, :expect) do
      def check? = expect.present?

      def to_client = {key:, text:}
    end

    FILES = {
      "tw" => JsonData.new("research/sentences.json", default: [], watch: true),
      "cn" => JsonData.new("research/sentences_cn.json", default: [], watch: true)
    }.freeze

    def self.current(edition)
      rows = FILES.fetch(edition).value
      @loaded ||= {}
      cached = @loaded[edition]
      return cached.last if cached&.first.equal?(rows)

      @loaded[edition] = [rows, new(rows)]
      @loaded[edition].last
    end

    def initialize(rows)
      @all = rows
        .map { |row|
          Item.new(
            key: row.fetch("key").to_s,
            text: row.fetch("text"),
            set: row["set"],
            group: row["group"],
            expect: row["expect"]
          )
        }
        .freeze
      @by_key = @all.index_by(&:key).freeze
    end

    def [](key) = @by_key[key.to_s]

    def regular = @all.reject(&:check?)

    def checks(expect) = @all.select { |item| item.expect == expect }

    def grouped? = regular.any? && regular.all?(&:group)

    def any? = @all.any?
  end
end
