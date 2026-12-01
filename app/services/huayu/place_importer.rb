# frozen_string_literal: true

module Huayu
  class PlaceImporter
    PATH = AppData.path("huayu/taiwan_places.json")
    SOURCE = "Taiwan places"

    Result = Data.define(:imported, :skipped)

    def initialize(path: PATH)
      @path = Pathname(path)
      @upserter = Lexemes::Upserter.new
    end

    def call
      return Result.new(imported: 0, skipped: 0) unless @path.exist?

      imported = 0
      skipped = 0

      entries.each do |entry|
        text = entry["text"].to_s.strip
        next skipped += 1 if text.blank?

        import(text, entry)
        imported += 1
      end

      Huayu::TextAnalyzer.reset_vocabulary!
      Result.new(imported:, skipped:)
    end

    private

    def import(text, entry)
      existing = @upserter.find_word(text)
      guarded = existing.present? && existing.data["placements"].present?
      homonym = !guarded && homonym?(entry, existing)
      owns = !guarded && !homonym
      readings = {"pinyin" => entry["pinyin"], "zhuyin" => entry["zhuyin"]}.compact_blank
      meanings = entry.slice(*Locales::STORED).compact_blank
      lexeme = @upserter.word(
        text,
        readings: owns ? readings : {},
        meanings: owns ? meanings : {},
        pos: ("N" if owns),
        source: SOURCE
      )
      data = lexeme.data.merge("place" => Array(entry["belongs"]))
      if homonym
        data = data.merge(Lexeme::PAGE_KEY => {"source" => SOURCE, "meanings" => meanings, "readings" => readings})
      end

      data = data.except(Lexeme::PAGE_KEY) if owns
      lexeme.data = data
      lexeme.save! if lexeme.changed?
    end

    def homonym?(entry, existing)
      return entry["homonym"] if [true, false].include?(entry["homonym"])

      existing.present? && existing.dictionary_word?
    end

    def entries
      JSON.parse(File.read(@path))
    end
  end
end
