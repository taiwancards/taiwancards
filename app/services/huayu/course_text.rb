# frozen_string_literal: true

module Huayu
  class CourseText
    def initialize(locale: I18n.locale, analyzer: TextAnalyzer.new(locale:))
      @analyzer = analyzer
    end

    def token_map(texts)
      texts = Array(texts).compact_blank.uniq
      texts.zip(tokens_of_texts(texts)).to_h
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

    def tokens_of_texts(texts)
      pieces = texts.map { |text| CoursePersona.pieces(text) }
      parts = pieces.flatten.grep(String).uniq.to_h { |text| [text, named(CourseSegmentation.parts(text))] }
      analyzed = @analyzer.analyze_map(parts.values.flatten(1).grep(String).map { |part| edges(part)[1] })
      cuts = parts.values.flatten(1).grep(Array).uniq
      cut = cuts.zip(@analyzer.analyze_cuts(cuts)).to_h
      pieces.map do |row|
        row.flat_map do |piece|
          next [piece] unless piece.is_a?(String)

          parts[piece].flat_map { |part| tokens_of(part, analyzed, cut) }
        end
      end
    end

    def named(parts) = parts.flat_map { |part| part.is_a?(String) ? CourseCast.pieces(part) : [part] }

    def tokens_of(part, analyzed, cut)
      case part
      when String
        lead, core, trail = edges(part)
        [*spacing(lead), *analyzed.fetch(core, []), *spacing(trail)]
      when Array
        cut.fetch(part).map { |token| CourseCast.names.fetch(token.text, token) }
      else
        [part]
      end
    end

    def edges(part) = part.match(/\A([[:space:]]*)(.*?)([[:space:]]*)\z/m).captures

    def spacing(text)
      text.empty? ? [] : [TextAnalyzer::Token.new(kind: :literal, text:, lexeme: nil, chars: [])]
    end
  end
end
