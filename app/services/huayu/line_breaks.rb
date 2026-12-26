# frozen_string_literal: true

module Huayu
  module LineBreaks
    OPENING = "「『（《〈〔【〖“‘(\\[{"
    LITERAL = %r{[[:space:]]+|[#{OPENING}]+|[\p{L}\p{M}\p{N}＿$%&@#+=]+(?:[.:,/'’-][\p{L}\p{N}]+)*|[^[:space:]\p{L}\p{M}\p{N}＿$%&@#+=#{OPENING}]+}
    HALF = "半"
    CLASSIFIER = "個"
    COUNT = /[一二三四五六七八九十百千萬億兩幾\d]\z/
    MIXED = /\p{Han}\P{Han}|\P{Han}\p{Han}/
    NUMERALS = /\A(?:[〇零一二三四五六七八九十百千萬億兩幾]+|[\d.,:]+)\z/

    Unit = Data.define(:text, :kind, :content) do
      def initialize(text:, kind: LineBreaks.kind_of(text), content: text) = super

      def core? = kind == :core

      def space? = kind == :space

      def numeral? = core? && text.match?(NUMERALS)
    end

    class << self
      def units(text)
        cursor = 0
        words = analyzer.segment(text).flat_map do |word|
          at = text.index(word, cursor)
          next [] if at.nil?

          between = text[cursor...at]
          cursor = at + word.length
          [*literals(between), Unit.new(text: word, kind: :core)]
        end

        words + literals(text[cursor..])
      end

      def sentence?(text) = text.length > TextAnalyzer::MAX_WORD || text.match?(MIXED)

      def literals(text) = text.scan(LITERAL).map { |piece| Unit.new(text: piece) }

      def kind_of(text)
        case text[0]
        when /[[:space:]]/
          :space
        when /[#{OPENING}]/o
          :opening
        when /[\p{L}\p{M}\p{N}＿$%&@#+=]/
          :core
        else
          :closing
        end
      end

      def groups(units)
        joined = units.each_index.slice_when { |_, at| apart?(units, at) }.map { |indexes| units.values_at(*indexes) }
        joined = bound(joined, joined.size - 2) if short?(joined.last)
        short?(joined.first) ? bound(joined, 0) : joined
      end

      private

      def analyzer = TextAnalyzer.new

      def apart?(units, at)
        before, after = units.values_at(at - 1, at)
        return !counted?(before, units[at + 1]) if after.space?
        return at < 2 || !counted?(units[at - 2], after) if before.space?
        return false if before.kind == :opening || after.kind == :closing || doubled?(before, after)

        after.text != HALF && !counted?(before, after) && !(before.numeral? && after.numeral?)
      end

      def doubled?(before, after) = before.text == after.text && before.text.match?(/\A\p{Han}\z/)

      def counted?(number, word)
        return false unless word&.core?

        (number.numeral? && word.text.length == 1) || (number.text.match?(COUNT) && word.text.start_with?(CLASSIFIER))
      end

      def bound(groups, at)
        pair = groups[at, 2]
        return groups if at.negative? || pair.size < 2 || pair.any? { |group| group.flatten.first.space? }

        [*groups[0...at], pair, *groups[(at + 2)..]]
      end

      def short?(group)
        units = Array(group).flatten
        units.any? && !units.first.space? && units.select(&:core?).sum { |unit| unit.text.length } <= 1
      end
    end
  end
end
