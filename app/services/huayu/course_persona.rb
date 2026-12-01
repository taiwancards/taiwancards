# frozen_string_literal: true

module Huayu
  module CoursePersona
    SLOT = /\{(name|country|age)(?::(from|in|to))?\}/
    SENTENCE_END = /(?:\A|[.!?…。！？]["»”」]?\s*)\z/
    MANDARIN = "zh"
    NAME = {"zh" => "小華", "zhuyin" => "ㄒㄧㄠˇ ㄏㄨㄚˊ", "pinyin" => "xiǎo huá"}.freeze
    AGE = {"number" => "25", "zh" => "二十五", "zhuyin" => "ㄦˋ ㄕˊ ㄨˇ", "pinyin" => "èrshíwǔ"}.freeze
    COUNTRIES = {"en" => "US", "ru" => "RU", "vi" => "VN", "de" => "DE", "ind" => "ID", "ja" => "JP"}.freeze

    Slot = Data.define(:name, :form, :opening) do
      def kind = :slot

      def lexeme = nil

      def key = [name, form].compact.join("_")
    end

    module_function

    def slots?(text) = text.to_s.match?(SLOT)

    def pieces(text)
      text = text.to_s
      return [text] unless slots?(text)

      pieces = []
      cursor = 0
      text.scan(SLOT) do
        match = Regexp.last_match
        before = text[cursor...match.begin(0)]
        pieces << before unless before.empty?
        pieces << Slot.new(name: match[1], form: match[2], opening: text[0...match.begin(0)].match?(SENTENCE_END))
        cursor = match.end(0)
      end

      pieces << text[cursor..] if cursor < text.length
      pieces
    end

    def fallback(slot, lang, locale: I18n.locale)
      label = lang == MANDARIN ? mandarin_fallback(slot, locale) : interface_fallback(slot, lang, locale)
      slot.opening ? label.sub(/\A\p{Ll}/, &:upcase) : label
    end

    def fallback_reading(slot, locale: I18n.locale)
      case slot.name
      when "name"
        NAME.slice("zhuyin", "pinyin")
      when "age"
        AGE.slice("zhuyin", "pinyin")
      else
        default_country(locale)&.slice("zhuyin", "pinyin")&.compact_blank.presence
      end
    end

    def plain(text, lang, locale: I18n.locale)
      return text if text.blank? || !slots?(text)

      pieces(text).map { |piece| piece.is_a?(Slot) ? fallback(piece, lang, locale:) : piece }.join
    end

    def default_country(locale = I18n.locale)
      CourseCountries.row(COUNTRIES.fetch(Locales.key(locale), COUNTRIES[Locales::DEFAULT]))
    end

    def mandarin_fallback(slot, locale)
      case slot.name
      when "name"
        NAME["zh"]
      when "age"
        AGE["zh"]
      else
        default_country(locale)&.dig("zh").to_s
      end
    end

    def interface_fallback(slot, lang, locale)
      case slot.name
      when "name"
        I18n.t("course.persona.fallback.name", locale: Locales::KEYS.key(lang) || lang)
      when "age"
        AGE["number"]
      else
        country_text(default_country(locale), lang, slot.form)
      end
    end

    def country_text(row, lang, form)
      return "" if row.nil?

      value = row[lang] || row[Locales::DEFAULT]
      return value.to_s unless value.is_a?(Hash)

      (form && value[form]).presence || value["name"].to_s
    end
  end
end
