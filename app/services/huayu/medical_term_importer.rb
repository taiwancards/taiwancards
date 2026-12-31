# frozen_string_literal: true

module Huayu
  class MedicalTermImporter
    PATH = AppData.path("huayu/medical_terms.json")
    ATTRIBUTION = NaerTermImporter::ATTRIBUTION
    SOURCE = "Medical terms"
    COLLECTION = "Medical terms"
    COLLECTION_POSITION = 911
    SECTIONS = %w[
      bones
      muscles
      vessels
      nerves
      viscera
      tissues
      physiology
      genetics
      microbes
      pathology
      cardiology
      internal
      neurology
      oncology
      infections
      surgery
      maternity
      senses
      tests
      imaging
      drugs
      devices
      epidemiology
      tcm
    ].freeze

    Result = Data.define(:total, :created, :updated)

    def initialize(path: PATH)
      @path = Pathname(path)
    end

    def call
      return Result.new(total: 0, created: 0, updated: 0) unless @path.exist?

      rows = JSON.parse(@path.read)
      written = Lexemes::BulkUpserter.new.call(own(rows).map { |row| entry(row) })
      placed = place(rows)
      TextAnalyzer.reset_vocabulary! if written.inserted.positive?
      Result.new(total: rows.size, created: written.inserted, updated: written.updated + placed)
    end

    private

    def own(rows)
      foreign = dictionary(rows).reject { |lexeme| lexeme.sources == [SOURCE] }.to_set(&:text)
      rows.select { |row| row["pinyin"].present? && foreign.exclude?(row["text"]) }
    end

    def entry(row)
      Lexemes::BulkUpserter::Entry.new(
        kind: :word,
        text: row["text"],
        readings: {"pinyin" => row["pinyin"], "zhuyin" => Zhuyin.from_pinyin(row["pinyin"]).to_s},
        meanings: Locales::STORED.index_with { |key| row[key] }.compact_blank,
        data: {"med" => medical(row), "attribution" => ATTRIBUTION},
        source: SOURCE
      )
    end

    def place(rows)
      lexemes = dictionary(rows)
        .order(kind: :desc)
        .reject { |lexeme| MedicineImporter::CATEGORIES.include?(lexeme.data.dig("med", "category")) }
        .index_by(&:text)
      listed = rows.select { |row| lexemes.key?(row["text"]) }
      arrange(listed.map { |row| lexemes[row["text"]].id })
      listed.count { |row| describe(lexemes[row["text"]], medical(row)) }
    end

    def describe(lexeme, med)
      return false if lexeme.data["med"] == med

      lexeme.update_column(:data, lexeme.data.merge("med" => med))
    end

    def medical(row) = {"category" => row["section"], "standard" => row["standard"]}.compact

    def dictionary(rows) = Lexeme.where(kind: Lexeme::DICTIONARY_KINDS, text: rows.pluck("text"))

    def arrange(ids)
      collection = Collection.find_or_create_by!(kind: :medicine, name: COLLECTION, user_id: nil) { |record|
        record.position = COLLECTION_POSITION
      }
      gone = collection.ordered_lexeme_ids - ids
      Lexeme.where(id: gone).update_all("data = data - 'med'")
      collection.remove_lexemes(collection.ordered_lexeme_ids)
      collection.add_lexemes(ids, start: 0)
    end
  end
end
