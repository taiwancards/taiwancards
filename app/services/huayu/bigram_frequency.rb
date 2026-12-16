# frozen_string_literal: true

module Huayu
  class BigramFrequency
    PATH = AppData.path("huayu/bigram_frequency.json")
    PRIORS_PATH = AppData.path("huayu/segmentation_priors.json")
    START = "<s>"
    TOKEN_PENALTY = 0.0
    FLOOR = 1e-9
    CACHE_LIMIT = 100_000

    class << self
      def instance
        @instance ||= new
      end

      delegate :cost, :available?, :knows?, :trained?, :size, :cached_entries, to: :instance

      def reset!
        @instance = nil
      end
    end

    def initialize(path: PATH)
      payload = File.exist?(path) ? JSON.parse(File.read(path)) : {}
      @table = {}
      (payload["bigram"] || {}).each do |context, followers|
        followers.each { |token, value| (@table[token] ||= {})[context] = value }
      end

      @weights = payload["lambda"] || {}
      @continuation = payload["continuation"] || {}
      if @continuation.values.any? { |value| value > 1 }
        @continuation = @continuation.transform_values { |value| value / 1_000_000.0 }
      end

      @counted = @continuation.keys.to_set
      @continuation = priors.merge(@continuation)

      @unigram = Huayu::WordFrequency.instance
      @cache = {}
      @cached = 0
    end

    def available?
      @table.any?
    end

    def size
      @table.size
    end

    def knows?(token)
      @table.key?(token) || @continuation.key?(token)
    end

    def trained?(token)
      @table.key?(token) || @counted.include?(token)
    end

    def cached_entries
      @cached
    end

    def cost(context, token)
      bucket = @cache[context]
      cached = bucket && bucket[token]
      return cached if cached

      probability = (@table[token] || {})[context].to_f
      probability += @weights[context].to_f * @continuation[token].to_f
      probability = FLOOR * fallback(token) if probability <= 0.0
      value = -Math.log(probability) + TOKEN_PENALTY

      if @cached >= CACHE_LIMIT
        @cache = {}
        @cached = 0
        bucket = nil
      end

      (bucket || (@cache[context] ||= {}))[token] = value
      @cached += 1
      value
    end

    private

    def priors
      names.merge(stated_priors)
    end

    def names
      prior = Huayu::SegmentationVocabulary.name_prior
      Huayu::SegmentationVocabulary.names.to_h { |text| [text, prior] }
    end

    def stated_priors
      return {} unless File.exist?(PRIORS_PATH)

      payload = JSON.parse(File.read(PRIORS_PATH))
      (payload["continuation"] || {}).transform_values(&:to_f).select { |_, value| value.positive? }
    rescue JSON::ParserError
      {}
    end

    def fallback(token)
      value = @unigram.per_million(token)
      value.positive? ? value / 1_000_000.0 : FLOOR
    end
  end
end
