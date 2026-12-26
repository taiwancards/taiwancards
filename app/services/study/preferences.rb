# frozen_string_literal: true

module Study
  class Preferences
    PREFS_KEY = "study"

    RANGES = {
      "desired_retention" => 0.7..0.99,
      "daily_new_limit" => 0..500,
      "daily_review_limit" => 10..1_000,
      "session_size" => 1..200,
      "learn_ahead_minutes" => 0..120
    }.freeze

    KEYS = RANGES.keys.freeze
    PACES = {"calm" => 0.87, "steady" => 0.9, "exam" => 0.95}.freeze
    EXACT = "exact"

    class << self
      def for(user = Current.user, settings: Setting.instance)
        new(user, settings)
      end

      def clamp(key, value)
        range = RANGES.fetch(key)
        return nil if value.blank?

        cast = key == "desired_retention" ? value.to_f : value.to_i
        cast.clamp(range.begin, range.end)
      end

      def sanitize(attributes)
        KEYS
          .filter_map { |key| [key, clamp(key, attributes[key])] if attributes.key?(key) }
          .to_h
          .compact
      end
    end

    def initialize(user, settings)
      @user = user
      @settings = settings
    end

    attr_reader :settings

    delegate :pron_auto, to: :settings

    def desired_retention = resolve("desired_retention")

    def daily_new_limit = resolve("daily_new_limit")

    def daily_review_limit = resolve("daily_review_limit")

    def pace = PACES.key(desired_retention) || EXACT

    def session_size = resolve("session_size")

    def learn_ahead_minutes = resolve("learn_ahead_minutes")

    def overrides
      @overrides ||= @user.is_a?(User) ? (@user.prefs[PREFS_KEY] || {}) : {}
    end

    def fsrs_parameters = Fsrs::Parameters.default(desired_retention:)

    private

    def resolve(key)
      self.class.clamp(key, overrides[key]) || settings.public_send(key)
    end
  end
end
