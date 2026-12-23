# frozen_string_literal: true

module Huayu
  class GrammarBlanks
    KEY = "blanks"

    Result = Data.define(:cards, :sentences, :changed)

    def call
      cards = Lexeme
        .where(kind: :grammar)
        .to_a
        .index_with { |card| GrammarLessons.find(card.data["grammar_slug"]) }
        .compact
      words = dictionary(cards.values)
      sentences = 0
      changed = 0

      cards.each do |card, lesson|
        blanks = lesson.examples.select { |example| blankable?(example, lesson.head, words) }.map(&:zh)
        sentences += blanks.size
        next if card.data[KEY] == blanks

        card.update!(data: card.data.merge(KEY => blanks))
        changed += 1
      end

      Result.new(cards: cards.size, sentences:, changed:)
    end

    private

    def dictionary(lessons)
      segments = lessons.flat_map { |lesson| lesson.examples.flat_map(&:segments) }.uniq
      Lexeme.where(kind: :word, text: segments).pluck(:text).to_set
    end

    def blankable?(example, head, words)
      return false if head.blank? || !example.zh.scan(head).one?

      from = example.zh.index(head)
      upto = from + head.length
      touching = placed(example).select { |start, segment| start < upto && start + segment.length > from }
      touching.any? &&
        touching.all? do |start, segment|
          (start >= from && start + segment.length <= upto) || words.exclude?(segment)
        end
    end

    def placed(example)
      cursor = 0
      example.segments.filter_map do |segment|
        start = example.zh.index(segment, cursor)
        next if start.nil?

        cursor = start + segment.length
        [start, segment]
      end
    end
  end
end
