# frozen_string_literal: true

module Study
  class Ordering
    Card = Data.define(:lexeme_id, :facet, :difficulty, :familiarity, :derived) do
      def token = "#{lexeme_id}:#{facet}"

      def fresh? = familiarity.nil?

      def facet_rank = [FACET_ORDER.index(facet) || FACET_ORDER.size, derived ? 1 : 0, facet]
    end

    KIND_WEIGHT = {"character" => 0, "word" => 1, "measure_word" => 1, "collocation" => 2, "phrase" => 2}.freeze
    FACET_ORDER = %w[recognition reading listening production tone writing].freeze

    def call(cards, sequence: nil)
      return [] if cards.empty?

      deal(hands(cards, sequence))
    end

    def easiest_first(cards)
      cards.sort_by { |card| [card.difficulty, card.lexeme_id, card.facet_rank] }
    end

    private

    def hands(cards, sequence)
      grouped = cards.group_by(&:lexeme_id)
      ranked = grouped.keys.sort_by { |id| [grouped[id].map(&:difficulty).min, id] }
      seated = sequence ? (sequence & ranked) | ranked : ranked
      seated.each_with_index.map { |id, seat| rotate(grouped[id].sort_by(&:facet_rank), seat) }
    end

    def rotate(pile, seat)
      pile.empty? ? pile : pile.rotate(seat % pile.size)
    end

    def deal(piles)
      depth = piles.map(&:size).max.to_i
      (0...depth).flat_map { |round| piles.filter_map { |pile| pile[round] } }
    end
  end
end
