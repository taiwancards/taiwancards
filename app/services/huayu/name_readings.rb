# frozen_string_literal: true

module Huayu
  class NameReadings
    LISTS = %w[huayu/moe4808.json huayu/moe_next6343.json].freeze
    POINTER = "huayu/name_readings.json"
    DATA = JsonData.new(POINTER, default: {}, watch: true)
    MOUNT = "json"
    PREFIX = "name-readings"
    DIGEST_LENGTH = 8
    SYLLABLE = /\A˙?[ㄅ-ㄯㆠ-ㆿ]+[ˊˇˋ˙]?\z/

    class << self
      def asset = DATA.value["asset"].presence

      def url
        name = asset
        name && SharedAssets.carried?(MOUNT, name) ? SharedAssets.url_for(MOUNT, name) : nil
      end
    end

    def initialize(directory: SharedAssets.directory(MOUNT), pointer: AppData.target_path(POINTER))
      @directory = Pathname(directory)
      @pointer = Pathname(pointer)
    end

    def call
      table = build
      body = JSON.generate(table)
      name = "#{PREFIX}-#{Digest::SHA256.hexdigest(body)[0, DIGEST_LENGTH]}.json"
      @directory.mkpath
      @directory.glob("#{PREFIX}-*.json").each { |old| old.delete unless old.basename.to_s == name }
      @directory.join(name).write(body)
      @pointer.dirname.mkpath
      @pointer.write("#{JSON.pretty_generate({"asset" => name, "characters" => table.size})}\n")
      DATA.reset!
      {asset: name, characters: table.size, bytes: body.bytesize}
    end

    def build
      characters = LISTS.flat_map { |file| JSON.parse(AppData.path(file).read) }.uniq
      lexemes = Lexeme.where(kind: :character, text: characters).index_by(&:text)
      characters.each_with_object({}) do |char, table|
        readings = entries(lexemes[char])
        table[char] = readings.join("|") if readings.any?
      end
    end

    private

    def entries(lexeme)
      return [] if lexeme.nil?

      lexeme
        .reading_set
        .filter_map do |reading|
          zhuyin = first_variant(reading["zhuyin"])
          pinyin = first_variant(reading["pinyin"]).downcase
          "#{zhuyin} #{pinyin}" if zhuyin.match?(SYLLABLE) && pinyin.match?(/\A\p{L}+\z/)
        end
        .uniq
    end

    def first_variant(value) = value.to_s.split(" / ").first.to_s.strip
  end
end
