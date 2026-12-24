# frozen_string_literal: true

module Huayu
  class PlaceGazetteerImporter
    PATH = AppData.path("huayu/places.jsonl")
    COLUMNS = %w[text kind county township trust pinyin zhuyin name_en latitude longitude].freeze
    SLICE = 5_000

    Result = Data.define(:total, :added, :removed) do
      def to_s = "#{total} names, #{added} added, #{removed} removed"
    end

    def initialize(path: PATH)
      @path = Pathname(path)
    end

    def call
      return Result.new(total: 0, added: 0, removed: 0) unless @path.exist?

      TextAnalyzer.reset_vocabulary!
      wanted = rows
      stored = Place.pluck(*COLUMNS, :id).to_h { |*values, id| [values, id] }
      added = wanted - stored.keys
      removed = stored.except(*wanted).values

      Place.transaction do
        removed.each_slice(SLICE) { |ids| Place.where(id: ids).delete_all }
        added.each_slice(SLICE) { |slice| Place.insert_all!(slice.map { |values| COLUMNS.zip(values).to_h }) }
      end

      PlaceNames.reset!
      Result.new(total: wanted.size, added: added.size, removed: removed.size)
    end

    private

    def rows
      entries = @path.each_line.map { |line| JSON.parse(line) }
      trust = trust_for(entries)

      entries
        .map do |entry|
          text, kind = entry.values_at("text", "kind")
          [
            text,
            kind,
            entry["county"].presence,
            entry["town"].presence,
            trust.call(text, kind),
            *entry.values_at("pinyin", "zhuyin", "en").map(&:presence),
            entry["lat"]&.to_f,
            entry["lon"]&.to_f
          ]
        end
        .uniq
    end

    def trust_for(entries)
      vocabulary = TextAnalyzer.vocabulary
      areas = entries.select { |entry| Place::AREAS.include?(entry["kind"]) }.pluck("text")

      PlaceTrust.new(
        words: vocabulary[:words] | vocabulary[:merges],
        blocked: SegmentationBlocks.words | Lexeme.where("data ? 'no_segment'").pluck(:text).to_set,
        places: Lexeme.where("data ? 'place'").pluck(:text).to_set | PlaceNames.spellings(areas)
      )
    end
  end
end
