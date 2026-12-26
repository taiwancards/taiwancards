# frozen_string_literal: true

module Graded
  class Placer
    def initialize(analyzer: Huayu::TextAnalyzer.new)
      @analyzer = analyzer
    end

    def call(raw)
      apart = raw.fetch("apart", [])
      lines = raw.fetch("lines").map { |line| line.merge("words" => words_in(line.fetch("zh"), apart)) }
      fit = Fit.new(lines.pluck("words").flatten)
      level = fit.level || Levels.hardest
      placed = {"id" => raw.fetch("id"), "level" => level.id, **raw.except("id", "level", "lines", "notes")}
      [placed.merge("lines" => lines, "notes" => raw.fetch("notes", [])), rank(level, fit, lines)]
    end

    def self.sort(placed)
      placed.each_with_index.sort_by { |(_, rank), index| [*rank, index] }.map { |(text, _), _| text }
    end

    private

    def words_in(line, apart)
      @analyzer.segment(line).flat_map { |word| apart.include?(word) ? word.chars : [word] }
    end

    def rank(level, fit, lines) = [level.index, fit.new_share(level).round(3), lines.sum { |line| line["words"].size }]
  end
end
