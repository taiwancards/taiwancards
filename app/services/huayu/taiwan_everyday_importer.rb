# frozen_string_literal: true

module Huayu
  class TaiwanEverydayImporter < CuratedPageImporter
    PATH = AppData.path("huayu/taiwan_everyday.json")
    SOURCE = "Taiwan everyday"
    COLLECTION = "Taiwan everyday"
    COLLECTION_KIND = :everyday
    COLLECTION_POSITION = 900
    DOMAINS = %w[
      food
      drinks
      breakfast
      produce
      life
      slang
      people
      work
      transport
      money
      payments
      housing
      civics
      places
      nature
      travel
      admin
      health
      leisure
      faith
      intimacy
      lgbt
    ]
      .freeze
    FORM_LABELS = %w[register insult domain].freeze

    private

    def accepted?(entry) = ORIGINS.include?(entry["origin"].to_s) && REGISTERS.include?(entry["register"].to_s)

    def import(entry, index)
      existing = @upserter.find_word(entry["text"])
      homonym = homonym?(entry, existing)
      lexeme = @upserter.word(
        entry["text"],
        readings: homonym && existing&.readings.present? ? {} : readings(entry),
        meanings: homonym ? {} : meanings(entry),
        source: SOURCE
      )
      lexeme.data = if homonym
        split(lexeme.data, entry, metadata(entry))
      else
        lexeme.data.except("insult").merge(metadata(entry)).except(Lexeme::PAGE_KEY)
      end

      lexeme.save! if lexeme.changed?

      @upserter.link_characters(lexeme)
      link_forms(lexeme, entry)
      collection.add_lexeme(lexeme, position: index)
      lexeme
    end

    def link_forms(lexeme, entry)
      %w[abbr full].each do |kind|
        form = short_form(entry, kind)
        next if form.nil?
        next if form["text"] == lexeme.text

        current = @upserter.find_word(form["text"])
        variant = @upserter.word(
          form["text"],
          readings: {"pinyin" => form["pinyin"], "zhuyin" => form["zhuyin"]}.compact_blank,
          meanings: meanings(entry).compact_blank,
          source: SOURCE,
          fill: current.present? && (current.dictionary_word? || current.page_side?)
        )
        counterpart = kind == "abbr" ? "full" : "abbr"
        variant.data = variant.data.merge("variant_of" => lexeme.text, counterpart => back_reference(lexeme))
        variant.data = variant.data.except(*FORM_LABELS).merge(form_labels(lexeme)) if labeled_by_form?(variant)
        variant.save! if variant.changed?
        @upserter.link_characters(variant)
      end
    end

    def labeled_by_form?(variant)
      (variant.sources & Lexeme::PAGE_SOURCES) == [SOURCE] &&
        variant.data["placements"].blank? &&
        !variant.page_side? &&
        !variant.dictionary_word?
    end

    def form_labels(lexeme)
      return {} unless lexeme.intimate_or_rude?

      {
        "register" => lexeme.page_register,
        "insult" => (true if lexeme.page_insult?),
        "domain" => lexeme.data["domain"]
      }.compact
    end

    def back_reference(lexeme)
      {
        "text" => lexeme.text,
        "pinyin" => lexeme.page_readings(rule: :yi_bu)["pinyin"],
        "zhuyin" => lexeme.page_readings(rule: :yi_bu)["zhuyin"]
      }.compact_blank
    end

    def placements(entry)
      primary = {"domain" => entry["domain"].presence || "life", "tag" => entry["tag"].presence}.compact
      extra = Array(entry["also"]).filter_map do |row|
        domain = row["domain"].presence
        next unless DOMAINS.include?(domain)

        {"domain" => domain, "tag" => row["tag"].presence}.compact
      end

      ([primary] + extra).uniq
    end

    def metadata(entry)
      {
        "taiwan_only" => entry.fetch("marked", true),
        "facets" => FACETS,
        "tier" => tier(entry),
        "rank" => entry["rank"].presence&.to_i,
        "origin" => entry["origin"],
        "register" => entry["register"],
        "insult" => (true if entry["insult"] == true),
        "domain" => entry["domain"].presence || "life",
        "china" => entry["china"].presence,
        "china_everyday" => entry["china_everyday"],
        "tag" => entry["tag"].presence,
        "placements" => placements(entry),
        "lines" => entry["lines"].presence,
        "lat" => entry["lat"],
        "lon" => entry["lon"],
        "hokkien" => hokkien(entry),
        "note" => note(entry),
        "examples" => examples(entry),
        "abbr" => short_form(entry, "abbr"),
        "full" => short_form(entry, "full"),
        "capital" => capital(entry)
      }.compact
    end

    def capital(entry)
      text = entry["capital"].presence
      return if text.nil?

      pinyin = entry["capital_pinyin"].presence
      {
        "text" => text,
        "pinyin" => pinyin,
        "zhuyin" => (Zhuyin.from_pinyin(pinyin) if pinyin),
        "meaning" => Locales::STORED.index_with { |key| entry["capital_#{key}"] }.compact_blank.presence
      }.compact
    end

    def short_form(entry, prefix)
      text = entry[prefix].presence
      return if text.nil?

      pinyin = entry["#{prefix}_pinyin"].presence
      {
        "text" => text,
        "pinyin" => pinyin,
        "zhuyin" => (Zhuyin.from_pinyin(pinyin) if pinyin),
        "note" => Locales::STORED.index_with { |key| entry["#{prefix}_note_#{key}"] }.compact_blank.presence
      }.compact
    end
  end
end
