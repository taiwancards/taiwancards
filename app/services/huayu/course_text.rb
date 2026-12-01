# frozen_string_literal: true

module Huayu
  class CourseText
    def initialize(locale: I18n.locale, analyzer: TextAnalyzer.new(locale:))
      @analyzer = analyzer
    end

    def tokens(lines)
      pieces = Array(lines).map { |line| CoursePersona.pieces(line.zh) }
      parts = pieces.flatten.grep(String).uniq.to_h { |text| [text, named(CourseSegmentation.parts(text))] }
      analyzed = @analyzer.analyze_map(parts.values.flatten(1).grep(String))
      cuts = parts.values.flatten(1).grep(Array).uniq
      cut = cuts.zip(@analyzer.analyze_cuts(cuts)).to_h
      pieces.map do |row|
        row.flat_map do |piece|
          next [piece] unless piece.is_a?(String)

          parts[piece].flat_map { |part| tokens_of(part, analyzed, cut) }
        end
      end
    end

    def labels(speakers) = words(Array(speakers) - CourseCast.forms)

    def words(texts)
      texts = Array(texts).compact_blank.uniq
      return {} if texts.empty?

      analyzed = @analyzer.analyze_map(texts)
      texts.each_with_object({}) do |text, found|
        tokens = analyzed.fetch(text, [])
        found[text] = tokens.first if tokens.one? && tokens.first.lexeme && tokens.first.text == text
      end
    end

    private

    def named(parts) = parts.flat_map { |part| part.is_a?(String) ? CourseCast.pieces(part) : [part] }

    def tokens_of(part, analyzed, cut)
      case part
      when String
        analyzed.fetch(part, [])
      when Array
        cut.fetch(part).map { |token| CourseCast.names.fetch(token.text, token) }
      else
        [part]
      end
    end
  end
end
