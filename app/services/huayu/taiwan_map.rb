# frozen_string_literal: true

module Huayu
  class TaiwanMap
    CONFIG = Rails.root.join("config/taiwan_map.json")
    MOUNT = "map"
    LIMIT = 12
    SHORTEST_WORD = 2
    GLOSSES = 60
    AREA_ENDINGS = %w[市 縣 區 鄉 鎮].freeze
    HAN = /\p{Han}/
    WORDS = /\A[\p{L}\p{M}\d' -]+\z/
    SECTION = /(?<=[路街道])(?:[一二三四五六七八九十]+段)?(?:\d+巷)?(?:\d+弄)?\z/
    LATIN = /\A[\p{Latin}\d' -]+\z/
    MARKS = "āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜü"
    PLAIN = "aaaaeeeeiiiioooouuuuuuuuu"
    SOUND = "translate(replace(places.pinyin, ' ', ''), '#{MARKS}', '#{PLAIN}')".freeze
    DISPUTED = "釣魚臺列嶼"
    ORDER = %w[
      county
      township
      station_hsr
      airport
      island
      mountain
      sight
      station_rail
      station_metro
      lake
      museum
      monument
      settlement
      village
      temple
    ]
      .freeze
    ISLANDS = {
      "臺灣" => [119.9, 21.85, 122.1, 25.35],
      "澎湖" => [119.3, 23.18, 119.73, 23.8],
      "金門" => [118.2, 24.36, 118.51, 24.55],
      "馬祖" => [119.9, 25.93, 120.52, 26.4],
      "烏坵" => [119.43, 24.97, 119.49, 25.01],
      "綠島" => [121.46, 22.62, 121.52, 22.69],
      "蘭嶼" => [121.48, 21.93, 121.63, 22.1],
      "小琉球" => [120.34, 22.31, 120.4, 22.36],
      "龜山島" => [121.92, 24.83, 121.97, 24.86],
      "東沙島" => [116.69, 20.68, 116.75, 20.72],
      "太平島" => [114.35, 10.37, 114.38, 10.385],
      "釣魚臺列嶼" => [123.42, 25.7, 123.72, 25.95]
    }.freeze

    class << self
      def config = @config ||= JSON.parse(CONFIG.read).freeze

      def base_url = asset(config["base"])

      def around_url = asset(config["around"])

      def places_url = asset(config["places"])

      def glyphs_url = "#{asset(config["glyphs"])}/{fontstack}/{range}.pbf"

      def sprite_url = asset("#{config["sprites"]}/light")

      def entry?(text) = entries.include?(text)

      def area_names
        rows = config["areas"].keys.map { |key| key.split("|").compact_blank.last }.uniq
        rows.index_with { |text| PlaceNames.label(text) }.reject { |text, label| text == label }
      end

      def word(kind) = config["words"][kind]

      def words = config["words"].values.uniq

      def group(kind) = config["groups"][kind]

      def area(county, township = nil) = config["areas"]["#{county}|#{township}"]

      def search(query, limit: LIMIT, locale: I18n.locale)
        text = query.to_s.strip
        return ranked(named(text), text, limit) if text.match?(HAN)
        return [] if text.length < SHORTEST_WORD || !text.match?(WORDS)

        spelled = text.match?(LATIN) ? ranked(sounded(text), text, limit) : []
        (spelled + translated(text, locale)).uniq.first(limit)
      end

      def road(name) = name.sub(SECTION, "")

      private

      def entries = @entries ||= config["entries"].to_set

      def asset(name) = SharedAssets.url_for(MOUNT, name)

      def ranked(scope, text, limit)
        scope.where.not(latitude: nil).order(Arel.sql(ranking(text))).limit(limit).to_a
      end

      def sounded(text)
        typed = Place.sanitize_sql_like(plain(text))
        Place.where(
          "#{SOUND} LIKE :sound OR lower(places.name_en) LIKE :name",
          sound: "#{typed.delete(" '")}%",
          name: "#{typed}%"
        )
      end

      def translated(text, locale)
        gloss = "lexemes.meanings ->> #{Lexeme.connection.quote(Locales.key(locale))}"
        words = Lexeme
          .where(kind: Lexeme::DICTIONARY_KINDS)
          .visible_to(nil)
          .where("#{gloss} ~* ?", "\\m#{Regexp.escape(text)}")
          .order(Arel.sql("char_length(#{gloss}), lexemes.id"))
          .limit(GLOSSES)
          .pluck(:text)
        names = words.flat_map { |word| [word, *AREA_ENDINGS.map { |ending| "#{word}#{ending}" }] }.uniq
        Place
          .where(text: names)
          .where
          .not(latitude: nil)
          .sort_by { |place| [names.index(place.text), ORDER.index(place.kind) || ORDER.size, place.id] }
      end

      def named(text)
        spellings = [text, *VariantForms.tai_twins(text)]
        spellings
          .map { |spelling| Place.where("places.text LIKE ?", "%#{Place.sanitize_sql_like(spelling)}%") }
          .reduce(:or)
      end

      def ranking(text)
        spellings = [text, *VariantForms.tai_twins(text)].map { |value| Place.connection.quote(value) }.join(", ")
        starts = Place.connection.quote("#{Place.sanitize_sql_like(spellings_head(text))}%")
        kinds = ORDER.each_with_index.map { |kind, index| "WHEN '#{kind}' THEN #{index}" }.join(" ")
        sound = Place.connection.quote(plain(text).delete(" '"))
        "CASE WHEN places.text IN (#{spellings}) OR #{SOUND} = #{sound} THEN 0 WHEN places.text LIKE #{starts} THEN 1 ELSE 2 END, " \
          "CASE places.kind #{kinds} ELSE #{ORDER.size} END, char_length(places.text), places.id"
      end

      def plain(text) = text.downcase.tr(MARKS, PLAIN)

      def spellings_head(text) = VariantForms.tai_twins(text).find { |twin| twin.include?("臺") } || text
    end
  end
end
