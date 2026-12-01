# frozen_string_literal: true

module Huayu
  class CuratedPageImporter
    ORIGINS = %w[hokkien japanese internet abbreviation taiwanese-mandarin].freeze
    REGISTERS = %w[neutral casual vulgar].freeze
    FACETS = %w[recognition production reading tone].freeze
    TAIGI_READINGS = %w[phonetic native].freeze
    DEFAULT_TIER = 2
    MIN_PRUNE_RATIO = 0.9

    Result = Data.define(:imported, :skipped, :dropped)
    PAGE_KEYS = (%w[note tag domain placements] + [Lexeme::PAGE_KEY]).freeze

    def initialize(path: self.class::PATH)
      @path = Pathname(path)
      @upserter = Lexemes::Upserter.new
    end

    def call
      return Result.new(imported: 0, skipped: 0, dropped: 0) unless @path.exist?

      imported = 0
      skipped = 0
      kept = []

      entries.each_with_index do |entry, index|
        if valid?(entry)
          kept << import(entry, index).id
          imported += 1
        else
          skipped += 1
        end
      end

      Result.new(imported:, skipped:, dropped: prune(kept))
    end

    private

    def entries = JSON.parse(@path.read)

    def prune(kept_ids)
      current = collection.collection_items.count
      return 0 if current.zero?
      return 0 if kept_ids.size < current * MIN_PRUNE_RATIO

      doomed = collection.collection_items.where.not(lexeme_id: kept_ids)
      release(Lexeme.where(id: doomed.select(:lexeme_id)).to_a)
      doomed.destroy_all.size
    end

    def release(lexemes)
      pages = CuratedGlosses.new
      lexemes.each do |lexeme|
        next if pages.owned(lexeme.text).any?

        lexeme.update!(data: lexeme.data.except(*PAGE_KEYS), sources: lexeme.sources - [self.class::SOURCE])
      end
    end

    def valid?(entry)
      entry["text"].present? && entry["pinyin"].present? && entry["en"].present? && accepted?(entry)
    end

    def accepted?(entry)
      (entry["origin"].blank? || ORIGINS.include?(entry["origin"].to_s)) &&
        (entry["register"].blank? || REGISTERS.include?(entry["register"].to_s))
    end

    def import(entry, index)
      existing = @upserter.find_word(entry["text"])
      guarded = guarded?(existing)
      homonym = guarded ? existing.page_side? : homonym?(entry, existing)
      owns = !guarded && !homonym
      lexeme = @upserter.word(
        entry["text"],
        readings: owns ? readings(entry) : {},
        meanings: owns ? meanings(entry) : {},
        source: self.class::SOURCE
      )
      lexeme.data = merged_data(lexeme, entry, guarded, homonym)
      lexeme.save! if lexeme.changed?

      @upserter.link_characters(lexeme)
      collection.add_lexeme(lexeme, position: index)
      lexeme
    end

    def readings(entry) = {"pinyin" => entry["pinyin"], "zhuyin" => zhuyin_for(entry)}

    def meanings(entry) = Locales::STORED.to_h { |key| [key, entry[key]] }

    def homonym?(entry, existing)
      return entry["homonym"] if [true, false].include?(entry["homonym"])

      existing.present? && existing.dictionary_word?
    end

    def guarded?(existing) = existing.present? && existing.data["placements"].present?

    def page_side(entry)
      {
        "source" => self.class::SOURCE,
        "meanings" => meanings(entry).compact_blank,
        "readings" => readings(entry).compact_blank
      }
    end

    def split(data, entry, metadata)
      data
        .merge(metadata.except(*Lexeme::PAGE_DESCRIPTIONS))
        .merge(Lexeme::PAGE_KEY => page_side(entry).merge(metadata.slice(*Lexeme::PAGE_DESCRIPTIONS)).compact)
    end

    def merged_data(lexeme, entry, guarded, homonym)
      data = lexeme.data.merge(payload(entry))
      unless homonym
        data = described(data, entry, guarded)
        return (guarded ? data : data.except(Lexeme::PAGE_KEY)).compact
      end

      side = guarded ? data.fetch(Lexeme::PAGE_KEY, {}).dup : page_side(entry)
      data.merge(Lexeme::PAGE_KEY => described(side, entry, guarded).compact).compact
    end

    def described(target, entry, guarded)
      refresh_examples(target, entry, guarded)
      shared_metadata(entry).each do |key, value|
        target[key] = guarded && target[key].present? ? completed(target[key], value) : value
      end

      target
    end

    def completed(stored, fresh)
      unless stored.is_a?(Hash) && fresh.is_a?(Hash) && stored[Locales::DEFAULT] == fresh[Locales::DEFAULT]
        return stored
      end

      fresh.merge(stored.compact_blank)
    end

    def payload(_entry) = {}

    def refresh_examples(_data, _entry, _guarded) = nil

    def shared_metadata(entry)
      {
        "origin" => entry["origin"].presence || "taiwanese-mandarin",
        "register" => entry["register"].presence || "neutral",
        "tier" => tier(entry),
        "facets" => FACETS,
        "taiwan_only" => (true if entry["marked"]),
        "china" => entry["china"].presence,
        "note" => note(entry)
      }
    end

    def note(entry) = Locales::STORED.to_h { |key| [key, entry["note_#{key}"]] }.compact_blank.presence

    def examples(entry)
      rows = entry["examples"].presence || [entry["example"]].compact
      rows
        .filter_map { |row| row.slice("zh", *Locales::STORED).compact_blank.presence if row.is_a?(Hash) }
        .presence
    end

    def examples_union(current, fresh)
      incoming = Array(fresh).index_by { |row| row["zh"] }
      kept = Array(current).map { |row| row.merge(incoming.delete(row["zh"]) || {}) }
      (kept + incoming.values).presence
    end

    def hokkien(entry)
      tailo = entry["tailo"].presence
      return if tailo.nil?

      {
        "tailo" => tailo,
        "hanzi" => entry["hokkien"].presence,
        "reading" => entry["taigi_reading"].presence_in(TAIGI_READINGS),
        "say" => {
          "zhuyin" => entry["say_zhuyin"].presence,
          "pinyin" => entry["say_pinyin"].presence
        }.compact_blank.presence
      }.compact
    end

    def tier(entry) = entry["tier"].presence&.to_i || DEFAULT_TIER

    def zhuyin_for(entry) = entry["zhuyin"].presence || Zhuyin.from_pinyin(entry["pinyin"]).to_s

    def collection
      @collection ||= Collection
        .find_or_create_by!(kind: self.class::COLLECTION_KIND, name: self.class::COLLECTION, user_id: nil) do |record|
          record.position = self.class::COLLECTION_POSITION
        end
    end
  end
end
