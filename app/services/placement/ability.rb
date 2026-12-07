# frozen_string_literal: true

module Placement
  class Ability
    MIN_GRADE = 0
    MAX_GRADE = 7
    LOW = -1.0
    HIGH = 8.5
    STEPS = 96
    SLOPE = 3.0
    SLIP = 0.05
    PRIOR_CENTER = 4.0
    PRIOR_SIGMA = 4.0
    GUESSES = [0.0, 0.25, 0.5].freeze
    DEFAULT_GUESS = 0.25

    Estimate = Data.define(:theta, :error, :grade, :position) do
      def cautious_grade = Ability.band(theta - error)[:grade]
    end

    def self.call(...) = new.call(...)

    def self.band(theta)
      clamped = theta.clamp(MIN_GRADE.to_f, MAX_GRADE + 0.999)
      grade = clamped.floor
      {grade:, position: (clamped - grade).clamp(0.0, 0.999)}
    end

    def self.success(theta, grade, guess)
      guess + ((1.0 - guess - SLIP) / (1.0 + Math.exp(-SLOPE * (theta - grade))))
    end

    def self.nearest_guess(value)
      return DEFAULT_GUESS if value.nil?

      GUESSES.min_by { |guess| (guess - value.to_f).abs }
    end

    POINTS = Array.new(STEPS) { |index| LOW + ((HIGH - LOW) * index / (STEPS - 1.0)) }.freeze

    LOG_LIKELIHOOD = (1..MAX_GRADE)
      .to_a
      .product(GUESSES, [true, false])
      .to_h { |grade, guess, correct|
        row = POINTS.map do |point|
          probability = success(point, grade, guess)
          Math.log(correct ? probability : 1.0 - probability)
        end

        [[grade, guess, correct], row.freeze]
      }
      .freeze

    def call(responses, center: PRIOR_CENTER, sigma: PRIOR_SIGMA)
      weights = posterior(responses, center, sigma)
      theta = POINTS.each_with_index.sum { |point, index| point * weights[index] }
      variance = POINTS.each_with_index.sum { |point, index| ((point - theta) ** 2) * weights[index] }

      Estimate.new(theta:, error: Math.sqrt(variance), **self.class.band(theta))
    end

    private

    def posterior(responses, center, sigma)
      logs = POINTS.map { |point| -((point - center) ** 2) / (2 * (sigma ** 2)) }

      Array(responses).each do |response|
        row = LOG_LIKELIHOOD[key(response)] || next
        row.each_with_index { |value, index| logs[index] += value }
      end

      top = logs.max
      weights = logs.map { |value| Math.exp(value - top) }
      total = weights.sum
      weights.map { |weight| weight / total }
    end

    def key(response)
      grade = (response["grade"] || response[:grade]).to_i.clamp(1, MAX_GRADE)
      guess = self.class.nearest_guess(response.key?("guess") ? response["guess"] : response[:guess])
      [grade, guess, (response["correct"] || response[:correct]) ? true : false]
    end
  end
end
