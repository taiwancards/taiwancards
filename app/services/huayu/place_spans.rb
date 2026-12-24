# frozen_string_literal: true

module Huayu
  class PlaceSpans
    ENABLED = true
    MAX_TOKENS = 8
    LENGTHS = 3..12
    ADMINISTRATIVE = /\A\p{Han}{2,}[縣市鄉鎮區里村]\z/
    BEFORE = %w[在 到 去 從 往 住 住在 來自 位於 經過 抵達 離開 前往 來到 回到].to_set.freeze
    AFTER = %w[里長 村長 里民 村民 里辦公處 村辦公處 社區 居民 一帶 附近].to_set.freeze

    Span = Data.define(:first, :last, :text, :places) do
      def overlaps?(other) = first <= other.last && other.first <= last
    end

    def call(lines)
      found = {}.compare_by_identity
      return found unless ENABLED

      candidates = lines.map { |tokens| [tokens, stretches(tokens)] }
      texts = candidates.flat_map { |_, stretches| stretches.map(&:last) }.uniq
      return found if texts.empty?

      places = Place.marked.where(text: texts).order(:id).group_by(&:text)
      return found if places.empty?

      candidates.each do |tokens, stretches|
        spans = accepted(tokens, stretches, places)
        found[tokens] = spans if spans.any?
      end

      found
    end

    private

    def stretches(tokens)
      tokens.each_with_index.flat_map do |token, last|
        next [] if token.kind == :literal || !PlaceTrust::ENDINGS.include?(token.text[-1])

        extend_left(tokens, last)
      end
    end

    def extend_left(tokens, last)
      text = tokens[last].text
      first = last - 1
      found = []

      while first >= 0 && last - first < MAX_TOKENS && tokens[first].kind != :literal
        text = tokens[first].text + text
        break if text.length > LENGTHS.end

        found << [first, last, text] if LENGTHS.cover?(text.length)
        first -= 1
      end

      found
    end

    def accepted(tokens, stretches, places)
      spans = stretches.filter_map do |first, last, text|
        rows = places[text]
        next if rows.nil?

        trusted = trusted(rows, tokens, first, last)
        Span.new(first:, last:, text:, places: nearest(trusted, tokens, first)) if trusted.any?
      end

      spans
        .sort_by { |span| [-span.text.length, span.first] }
        .each_with_object([]) { |span, taken| taken << span if taken.none? { |other| other.overlaps?(span) } }
        .sort_by(&:first)
    end

    def trusted(rows, tokens, first, last)
      return rows if rows.any?(&:free?)

      chained, cued = rows.partition(&:chained?)
      township = [word_at(tokens, first - 1)].compact
      own = chained.select { |row| named?(row.township, township) }
      cued.any? && cued?(tokens, first, last) ? cued + own : own
    end

    def cued?(tokens, first, last)
      before = word_at(tokens, first - 1)
      after = word_at(tokens, last + 1)
      return true if after && AFTER.include?(after)
      return false if before.nil?

      BEFORE.include?(before) || PlaceNames.evidence.include?(before) || before.match?(ADMINISTRATIVE)
    end

    def nearest(rows, tokens, first)
      before = [word_at(tokens, first - 1), word_at(tokens, first - 2)].compact
      by_township = rows.select { |row| named?(row.township, before) }
      by_county = (by_township.presence || rows).select { |row| named?(row.county, before) }
      by_county.presence || by_township.presence || rows
    end

    def named?(area, words)
      area && words.any? { |word| word == area || (word.length > 1 && word == area[0...-1]) }
    end

    def word_at(tokens, index)
      return nil if index.negative?

      token = tokens[index]
      token.text if token && token.kind != :literal
    end
  end
end
