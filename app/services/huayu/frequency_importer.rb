# frozen_string_literal: true

module Huayu
  class FrequencyImporter
    CHARS_PATH = AppData.path("dictionaries/sources/moe/hanzi_table_202209.xlsx")
    WORDS_PATH = AppData.path("dictionaries/sources/moe/frequency_table_1141208.xlsx")

    def initialize(chars_path: CHARS_PATH, words_path: WORDS_PATH)
      @chars_path = Pathname(chars_path)
      @words_path = Pathname(words_path)
    end

    def call
      {
        characters: import(@chars_path, :character, text_col: 2, freq_col: 5),
        words: import(@words_path, :word, text_col: 2, freq_col: 12)
      }
    end

    private

    def import(path, kind, text_col:, freq_col:)
      return {ranked: 0, applied: 0, missing: 0} unless path.exist?

      ranks = ranks_from(path, text_col:, freq_col:)
      patches = []
      missing = 0

      ranks.each_slice(1000) do |slice|
        texts = slice.to_h
        found = Lexeme
          .where(kind: Lexeme.kinds[kind], text: texts.keys)
          .pluck(:text, :id, Arel.sql("data->'freq_rank'"))
          .to_h { |text, id, rank| [text, [id, rank]] }
        missing += texts.size - found.size
        found.each do |text, (id, rank)|
          patches << [id, {"freq_rank" => texts[text]}] unless rank == texts[text]
        end
      end

      applied = Bulk.patch(
        target: "lexemes",
        columns: {"patch" => "jsonb"},
        rows: patches,
        set: "data = lexemes.data || bulk_patch.patch"
      )

      {ranked: ranks.size, applied:, missing:, cleared: clear_unranked(kind, ranks)}
    end

    def clear_unranked(kind, ranks)
      stale = Lexeme.where(kind: Lexeme.kinds[kind]).where("jsonb_exists(data, 'freq_rank')").pluck(:id, :text)
      ids = stale.filter_map { |id, text| id unless ranks.key?(text) }
      ids.each_slice(1000).sum { |slice| Lexeme.where(id: slice).update_all("data = data - 'freq_rank'") }
    end

    def ranks_from(path, text_col:, freq_col:)
      require "roo"

      sheet = Roo::Spreadsheet.open(path.to_s).sheet(0)
      best = {}

      (2..sheet.last_row).each do |row|
        text = sheet.cell(row, text_col).to_s.strip
        next if text.empty?

        freq = sheet.cell(row, freq_col).to_s.gsub(/[^0-9.]/, "").to_f
        best[text] = freq if best[text].nil? || freq > best[text]
      end

      best.sort_by { |_text, freq| -freq }.each_with_index.to_h { |(text, _freq), index| [text, index + 1] }
    end
  end
end
