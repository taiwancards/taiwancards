# frozen_string_literal: true

module Huayu
  class SentenceWordLinker
    LIMIT = 50
    PAGE = 1_000
    FLUSH = 5_000
    SLACK = 2
    COLUMNS = %w[sentence_id lexeme_id gdex].freeze
    SCALE = ExampleQuality::SCALE
    MASK = (1 << 32) - 1
    EXCLUSIONS = JsonData.new("huayu/example_exclusions.json", watch: true)
    PHRASES = JsonData.new("huayu/example_phrases.json", watch: true)

    def initialize(io: $stdout, limit: LIMIT, quality: ExampleQuality.instance)
      @io = io
      @limit = limit
      @quality = quality
    end

    def call
      SentenceWord.delete_all

      word_ids = Lexeme.in_order_of(:kind, %i[character collocation word]).pluck(:text, :id).to_h
      best = Hash.new { |memo, key| memo[key] = [] }
      scanned = 0

      each_page do |rows|
        rows.each do |id, text, data|
          scanned += 1
          collect(id, text, data, word_ids, best)
        end
      end

      written = persist(best)
      @io.puts(format("sentences scanned    : %8d", scanned))
      @io.puts(format("examples recorded    : %8d", written))
      @io.puts(format("words with examples  : %8d", best.size))
      @io.puts(format("cap per word         : %8d", @limit))
      written
    end

    private

    def each_page
      scope = Lexeme.where(kind: :sentence).order(:id)
      cursor = 0

      loop do
        rows = scope.where(id: cursor..).limit(PAGE).pluck(:id, :text, :data)
        break if rows.empty?

        yield(rows)
        cursor = rows.last.first + 1
      end
    end

    def collect(id, text, data, word_ids, best)
      segments = Array(data["segments"])
      context = @quality.context(
        text:,
        segments:,
        difficulty: data["difficulty"].to_i,
        taiwan: data["taiwan"].to_i,
        audio: data.key?("audio")
      )
      return if context.nil?

      units = segments.flat_map do |unit|
        lexeme_id = VariantForms.lookup(word_ids, unit)
        lexeme_id ? [[unit, lexeme_id]] : unit.chars.map { |char| [char, word_ids[char]] }
      end

      units.concat(phrases_in(text, word_ids)).uniq(&:last).each do |unit, lexeme_id|
        next if lexeme_id.nil? || misleading?(unit, text)

        gdex = @quality.score(context, unit)
        next if gdex.zero?

        bucket = best[lexeme_id]
        bucket << (((SCALE - gdex) << 32) | id)
        prune(bucket) if bucket.length > @limit * SLACK
      end
    end

    def phrases_in(text, word_ids)
      return [] unless text.match?(phrase_pattern)

      PHRASES.value.filter_map do |phrase, sentences|
        next unless text.include?(phrase)

        [phrase, word_ids[phrase]] if sentences == true || sentences.include?(text)
      end
    end

    def phrase_pattern
      @phrase_pattern ||= Regexp.union(PHRASES.value.keys)
    end

    def misleading?(unit, text)
      rule = exclusions[unit]
      return false if rule.nil?

      rule.is_a?(Regexp) ? !rule.match?(text) : rule.include?(text)
    end

    def exclusions
      @exclusions ||= EXCLUSIONS.value.transform_values { |rule| rule.is_a?(String) ? Regexp.new(rule) : rule.to_set }
    end

    def prune(bucket)
      bucket.sort!
      bucket.slice!(@limit..)
    end

    def persist(best)
      written = 0
      buffer = []

      best.each do |lexeme_id, bucket|
        prune(bucket)
        bucket.each { |packed| buffer << [packed & MASK, lexeme_id, SCALE - (packed >> 32)] }
        next if buffer.length < FLUSH

        written += flush(buffer)
        buffer = []
      end

      written + flush(buffer)
    end

    def flush(rows)
      return 0 if rows.empty?

      Bulk.insert(target: "sentence_words", columns: COLUMNS, rows:)
    end
  end
end
