# frozen_string_literal: true

module Huayu
  class ChinaVocabularyPurge
    KINDS = %i[character word collocation measure_word].freeze
    LEVEL_KEYS = %w[tocfl_level tbcl_grade].freeze
    REJECT_STORES = [WordRejectStore, CollocationRejectStore].freeze
    REJECT_REASON = "off_taiwan"

    def initialize(io: $stdout)
      @io = io
    end

    def drift? = verdicts.first.any?

    def call(dry_run: false)
      removable, review = verdicts
      studied = LexemeMemory.where(lexeme_id: removable.map(&:first)).distinct.pluck(:lexeme_id).to_set

      report(removable, studied, review)
      return {found: removable.size, removed: 0, studied: studied.size, review: review.size} if dry_run

      removable.map(&:first).each_slice(200) { |slice| Lexeme.where(id: slice).destroy_all }
      TextAnalyzer.reset_vocabulary! if removable.any?
      @verdicts = nil

      {found: removable.size, removed: removable.size, studied: studied.size, review: review.size}
    end

    private

    def verdicts
      @verdicts ||= begin
        rejected = rejected_texts
        candidates(rejected).partition { |_id, text, data| removable?(text, data, rejected) }
      end
    end

    def removable?(text, data, rejected)
      return true if rejected.include?(text)
      return true if ChinaGuard.instance.erhua?(text)

      ChinaGuard.instance.markers.include?(text) || LEVEL_KEYS.any? { |key| data[key].present? }
    end

    def candidates(rejected)
      patterns = [ChinaGuard::ERHUA, *ChinaGuard.instance.markers].map { |marker|
        "%#{ActiveRecord::Base.sanitize_sql_like(marker)}%"
      }
      listed = rejected.any? ? rejected.to_a : [""]

      Lexeme
        .where(kind: KINDS)
        .where
        .not("sources @> ?", [TaiwanEverydayImporter::SOURCE].to_json)
        .where("lexemes.text LIKE ANY (ARRAY[:patterns]) OR lexemes.text IN (:listed)", patterns:, listed:)
        .pluck(:id, :text, :data)
        .select { |_id, text, _data| rejected.include?(text) || ChinaGuard.marker?(text) }
    end

    def rejected_texts
      REJECT_STORES
        .flat_map { |store| store.read.select { |entry| entry.reason == REJECT_REASON }.map(&:text) }
        .to_set
    end

    def report(removable, studied, review)
      @io.puts(format("China vocabulary to remove: %d", removable.size))
      removable.map { |_id, text, _data| text }.each_slice(12) { |slice| @io.puts("  #{slice.join(" ")}") }

      if studied.any?
        @io.puts("  studied, removed with their memories: #{Lexeme.where(id: studied).pluck(:text).join(" ")}")
      end

      return if review.empty?

      @io.puts(format("compounds holding a China marker, left for review: %d", review.size))
      review.map { |_id, text, _data| text }.each_slice(12) { |slice| @io.puts("  #{slice.join(" ")}") }
    end
  end
end
