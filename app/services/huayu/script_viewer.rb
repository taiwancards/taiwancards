# frozen_string_literal: true

module Huayu
  class ScriptViewer
    SAMPLE = CopybookSheet::SAMPLE
    FONT_SCRIPTS = Calligraphy::FONTS.keys.freeze
    LIVING_SCRIPTS = %w[running cursive].freeze

    Column = Data.define(:script, :font, :gaps, :shown, :notes, :note)
    Strip = Data.define(:script, :works)

    def initialize(typed)
      @typed = typed.to_s[CopybookSheet::HAN]
    end

    def character = accepted? ? @typed : SAMPLE

    def accepted? = @typed.present? && StrokeData.has?(@typed)

    def standard = CopybookSheet::STANDARD.value

    def composed = Array(Calligraphy::SEAL.value["composed"])

    def columns
      (FONT_SCRIPTS & CopybookSheet.scripts).map do |script|
        gaps = CopybookSheet::FONT_GAPS.fetch(script, [])
        Column.new(
          script:,
          font: Calligraphy.font(script).on_demand,
          gaps:,
          shown: standard.include?(character) && gaps.exclude?(character),
          notes: script == "seal" ? seal_notes : [],
          note: Calligraphy.seal_label([character])
        )
      end
    end

    def strips
      LIVING_SCRIPTS.filter_map do |script|
        works = Calligraphy.works(script:)
        first, others = works.each_with_index.partition { |work, _| work.characters.include?(character) }
        Strip.new(script:, works: first + others) if works.any?
      end
    end

    private

    def seal_notes
      Calligraphy::SEAL.value.key?("composed") ? %w[seal_attested seal_composed] : %w[seal_general]
    end
  end
end
