# frozen_string_literal: true

module Content
  class Preload
    CACHES = {
      "word_frequency" => -> { Huayu::WordFrequency.instance },
      "bigram_frequency" => -> { Huayu::BigramFrequency.instance },
      "segmentation_vocabulary" => -> { Huayu::SegmentationVocabulary.words },
      "text_analyzer_vocabulary" => -> { Huayu::TextAnalyzer.vocabulary },
      "stroke_data" => -> { [Huayu::StrokeData.has?("一"), Huayu::StrokeData.version] },
      "character_tiers" => -> { Huayu::CharacterTiers.instance },
      "character_sheets" => -> {
        Huayu::CharacterSheet.levels.each { |level| Huayu::CharacterSheet.new(level:).level_groups }
      }
    }.freeze

    Result = Data.define(:warmed, :failed) do
      def to_s = "preload: #{warmed} caches warmed#{", #{failed} unavailable" unless failed.zero?}"
    end

    def call
      warmed = 0
      failed = 0

      CACHES.each do |name, cache|
        cache.call
        warmed += 1
      rescue StandardError => e
        failed += 1
        Rails.logger.error("preload: #{name} unavailable: #{e.class}: #{e.message}")
      end

      Result.new(warmed:, failed:)
    end
  end
end
