# frozen_string_literal: true

module Site
  class Counts
    KEY = "landing/counts/v7"
    TTL = 12.hours
    LEXEMES = %i[radicals characters words collocations sentences].freeze
    KINDS = [*LEXEMES, :places].freeze

    class << self
      def fetch
        Rails.cache.fetch(KEY, expires_in: TTL) { compute }
      end

      def warm!
        Rails.cache.write(KEY, compute, expires_in: TTL)
      end

      def reset!
        Rails.cache.delete(KEY)
      end

      def compute
        counted = Lexeme.unrestricted.group(:kind).count
        LEXEMES.index_with { |name| counted[name.to_s.singularize].to_i }.merge(places: Place.count)
      end
    end
  end
end
