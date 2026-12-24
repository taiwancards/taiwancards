# frozen_string_literal: true

module Huayu
  class PlaceNames
    TTL = 1.hour.to_i
    CACHE = ProcessCache.new(ttl: TTL, limit: 1)
    SIDES = {
      "東區" => "east",
      "西區" => "west",
      "南區" => "south",
      "北區" => "north",
      "中區" => "central",
      "中西區" => "west_central"
    }.freeze
    TOWNS = {"區" => "district", "鄉" => "rural", "鎮" => "urban", "市" => "city"}.freeze
    ENGLISH_SUFFIX = / (?:District|Township|City|County)\z/
    COUNTY_TAIL = /\s*(?:[—(;,]| – ).*\z/
    KEPT_IN_JAPANESE = %w[龍 蘆].freeze
    TOWN_NAMES = {
      "ru" => [
        /(?:район|волость|посёлок|город) (\p{Lu}\p{L}+) в /,
        /(?:волость|посёлок|город) (\p{Lu}\p{L}+)(?:,| \()/,
        /(\p{Lu}\p{L}+)(?:,| —) (?:район|уезд|волость|посёлок|город)/
      ],
      "vi" => [/\A(?:quận|hương|trấn|thành phố)(?: \([^)]*\))? (.+?)(?= trực thuộc| thuộc|,| —|;|\z)/]
    }.freeze

    Table = Data.define(:spellings, :labels)

    class << self
      def label(text, locale = I18n.locale) = table.labels.dig(text, locale.to_s) || text

      def side?(text) = SIDES.key?(text)

      def evidence = table.spellings

      def spellings(names)
        names.flat_map { |name| [name, name[0...-1]] }.select { |name| name.length > 1 }.to_set
      end

      def reset! = CACHE.clear

      private

      def table
        held = CACHE.read(:table)
        return held.value if held

        built = build
        built.labels.any? ? CACHE.write(:table, built) : built
      end

      def build
        areas = Place.areas.pluck(:text, :kind, :name_en).uniq(&:first)
        names = spellings(areas.map(&:first))
        glosses = glosses_for(names)

        labels = areas.to_h do |text, kind, english|
          own = [text, text[0...-1]].flat_map { |name| glosses.fetch(name, []) }
          [text, Locales::ALL.index_with { |locale| area_label(kind, text, english, own, locale) }]
        end

        Table.new(spellings: names, labels:)
      end

      def glosses_for(names)
        Lexeme
          .where(kind: %i[word collocation], text: names)
          .pluck(:text, :meanings, Arel.sql("data -> '#{Lexeme::PAGE_KEY}' -> 'meanings'"))
          .group_by(&:first)
          .transform_values { |rows| rows.flat_map { |row| row.drop(1) }.compact }
      end

      def area_label(kind, *) = kind == "county" ? county_label(*) : town_label(*)

      def county_label(text, english, glosses, locale)
        return english || text if locale == "en"
        return japanese(text) if locale == "ja"

        gloss = glosses.first.to_h[Locales.key(locale)]
        Array(gloss).first.to_s.sub(COUNTY_TAIL, "").presence || plain(english) || text
      end

      def plain(english) = english.to_s.sub(ENGLISH_SUFFIX, "").presence

      def town_label(text, english, glosses, locale)
        return japanese(text) if locale == "ja"
        return I18n.t("places.sides.#{SIDES[text]}", locale:) if side?(text)

        name = written(glosses, locale) || plain(english)
        name ? I18n.t("places.towns.#{TOWNS.fetch(text[-1], "district")}", name:, locale:) : text
      end

      def written(glosses, locale)
        texts = glosses.flat_map { |gloss| Array(gloss[Locales.key(locale)]) }
        TOWN_NAMES.fetch(locale, []).each do |pattern|
          texts.each { |text| (name = text[pattern, 1]) && (return name) }
        end

        nil
      end

      def japanese(text)
        text
          .each_char
          .map { |char| (KanjiBridge.character(char)&.jp.presence unless KEPT_IN_JAPANESE.include?(char)) || char }
          .join
      end
    end
  end
end
