# frozen_string_literal: true

module Textbook
  module Cloze
    OPEN = "["
    CLOSE = "]"

    Gap = Data.define(:index, :answer)
    Piece = Data.define(:kind, :text, :token, :gap, :inside) do
      def self.token(token) = new(kind: :token, text: token.text, token:, gap: nil, inside: nil)

      def self.text(text) = new(kind: :text, text:, token: nil, gap: nil, inside: nil)

      def self.gap(gap) = new(kind: :gap, text: gap.answer, token: nil, gap:, inside: [])
    end

    module_function

    def problems(text)
      found = []
      depth = 0
      current = +""
      text.to_s.each_char do |char|
        case char
        when OPEN
          found << "nested brackets" if depth.positive?
          depth += 1
          current = +""
        when CLOSE
          if depth.zero?
            found << "unbalanced brackets"
          else
            found << "empty brackets" if current.strip.empty?
            depth -= 1
          end
        else
          current << char if depth.positive?
        end
      end

      found << "unbalanced brackets" if depth.positive?
      found.uniq
    end

    def parse(text)
      gaps = 0
      text.to_s.split(/(\[[^\[\]]*\])/).filter_map do |part|
        next if part.empty?
        next part unless part.start_with?(OPEN) && part.end_with?(CLOSE)

        Gap.new(index: (gaps += 1) - 1, answer: part[1...-1])
      end
    end

    def answers(text) = parse(text).grep(Gap).map(&:answer)

    def plain(text) = parse(text).map { |piece| piece.is_a?(Gap) ? piece.answer : piece }.join

    def gap?(text) = parse(text).any?(Gap)

    def layout(text, tokens, offset: 0)
      pieces = parse(text)
      tokens = Array(tokens)
      plain = pieces.map { |piece| piece.is_a?(Gap) ? piece.answer : piece }.join
      return fallback(pieces, offset) unless tokens.map(&:text).join == plain

      spans = gap_spans(pieces, offset)
      out = []
      position = 0
      tokens.each do |token|
        place(token, position, spans, out)
        position += token.text.length
      end

      out
    end

    def gap_spans(pieces, offset)
      position = 0
      pieces.filter_map do |piece|
        if piece.is_a?(Gap)
          span = [position...(position + piece.answer.length), Piece.gap(piece.with(index: piece.index + offset))]
          position += piece.answer.length
          span
        else
          position += piece.length
          nil
        end
      end
    end

    def place(token, start, spans, out)
      stop = start + token.text.length
      touched = spans.select { |range, _| range.begin < stop && start < range.end }
      return out << Piece.token(token) if touched.empty?

      cursor = start
      touched.each do |range, gap|
        out << Piece.text(token.text[(cursor - start)...(range.begin - start)]) if range.begin > cursor
        out << gap unless out.any? { |piece| piece.equal?(gap) }
        inner_from = [range.begin, start].max
        inner_to = [range.end, stop].min
        if range.cover?(start) && stop <= range.end
          gap.inside << Piece.token(token)
        else
          gap.inside << Piece.text(token.text[(inner_from - start)...(inner_to - start)])
        end

        cursor = inner_to
      end

      out << Piece.text(token.text[(cursor - start)..]) if cursor < stop
    end

    def fallback(pieces, offset)
      pieces.map do |piece|
        next Piece.text(piece) unless piece.is_a?(Gap)

        Piece.gap(piece.with(index: piece.index + offset)).tap { |gap| gap.inside << Piece.text(piece.answer) }
      end
    end
  end
end
