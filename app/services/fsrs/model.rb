# frozen_string_literal: true

module Fsrs
  class Model
    WEIGHTS = [
      0.1104,
      2.2395,
      3.9221,
      11.7841,
      6.1686,
      0.6457,
      3.6807,
      1.9795,
      0.0,
      1.3826,
      0.7024,
      0.5999,
      0.8146,
      0.6398,
      1.0,
      1.3207,
      0.6707,
      3.8668,
      0.4416,
      0.0934,
      1.8631,
      0.6162,
      1.0869,
      0.1567,
      0.0801,
      0.2421,
      0.9464,
      0.1433,
      0.7145,
      0.0,
      0.5667,
      0.3734,
      0.5333,
      0.3048
    ].freeze
    STABILITY = 0.0001..36_500.0
    DIFFICULTY = 1.0..10.0
    FAST_SHARE = 0.8
    MIDDLE_DIFFICULTY = 5.0
    REVERSION = 0.01
    DECAY = 0.01..0.95
    MARGIN = 1e-5
    EXPONENT_LIMIT = 60.0
    SLOW_WEIGHTS = 7
    FAST_WEIGHTS = 15
    LONGEST = 36_500.0
    SHORTEST = 1.0 / 86_400
    BISECTIONS = 60

    KEPT = 0.9

    Memory = Data.define(:slow_stability, :fast_stability, :difficulty)

    def initialize(weights = WEIGHTS)
      @w = weights
      @slow_decay = -@w[24].clamp(DECAY)
      @slow_factor = (@w[26] ** (1 / @slow_decay)) - 1
    end

    def first(grade)
      slow = @w[grade - 1].clamp(STABILITY)

      steady(slow, initial_difficulty(grade).clamp(DIFFICULTY))
    end

    def next(memory, days, grade)
      recall = retrievability(memory, days)
      fast_recall = fast_retrievability(memory.fast_stability, days)
      slow = next_stability(memory.slow_stability, memory.difficulty, recall, grade, SLOW_WEIGHTS)
      fast = next_stability(memory.fast_stability, memory.difficulty, fast_recall, grade, FAST_WEIGHTS)
      fast = [fast, slow * FAST_SHARE].min if grade == 1

      Memory.new(
        slow_stability: slow.clamp(STABILITY),
        fast_stability: fast.clamp(STABILITY),
        difficulty: next_difficulty(memory.difficulty, recall, grade)
      )
    end

    def lasting(days, difficulty)
      slow = bisect(STABILITY.begin, STABILITY.end) { |value| retrievability(steady(value, difficulty), days) < KEPT }

      steady(slow, difficulty)
    end

    def days_kept(memory) = interval(memory, KEPT)

    def retrievability(memory, days)
      days = [days, 0.0].max
      offset = memory.difficulty - MIDDLE_DIFFICULTY
      pace = Math.exp(offset * (@w[32] - 0.3))
      slow = ((days / memory.slow_stability * @slow_factor * pace) + 1) ** @slow_decay
      fast = fast_retrievability(memory.fast_stability, days)
      fast_share = @w[27] * (memory.fast_stability ** -@w[29])
      slow_share = @w[28] * (memory.slow_stability ** @w[30]) * Math.exp(offset * (@w[31] - 0.5))
      mixed = ((fast_share * fast) + (slow_share * slow)) / (fast_share + slow_share)

      MARGIN + (mixed * (1 - (2 * MARGIN)))
    end

    def interval(memory, retention)
      return LONGEST if retrievability(memory, LONGEST) > retention

      bisect(SHORTEST, LONGEST) { |days| retrievability(memory, days) > retention }
    end

    private

    def steady(slow, difficulty)
      Memory.new(slow_stability: slow, fast_stability: (slow * FAST_SHARE).clamp(STABILITY), difficulty:)
    end

    def bisect(low, high)
      BISECTIONS.times do
        middle = Math.sqrt(low * high)
        yield(middle) ? low = middle : high = middle
      end
      low
    end

    def fast_retrievability(stability, days)
      decay = -(@w[23] * (stability ** (@w[33] - 0.3))).clamp(DECAY)
      factor = Math.exp([Math.log(@w[25]) / decay, EXPONENT_LIMIT].min) - 1

      (([days, 0.0].max / stability * factor) + 1) ** decay
    end

    def next_stability(stability, difficulty, recall, grade, at)
      lapsed = [
        stability,
        @w[at + 3] * (((stability + 1) ** @w[at + 4]) - 1) * Math.exp((1 - recall) * @w[at + 5])
      ].min
      return lapsed if grade == 1

      growth = Math.exp(@w[at] - 1.5) * (11 - difficulty) * (stability ** -@w[at + 1]) *
        (Math.exp((1 - recall) * @w[at + 2]) - 1) * grade_weight(grade, at)
      [lapsed, stability * (1 + growth)].max
    end

    def grade_weight(grade, at)
      case grade
      when 2 then @w[at + 6]
      when 4 then @w[at + 7]
      else 1.0
      end
    end

    def initial_difficulty(grade) = @w[4] - Math.exp(@w[5] * (grade - 1)) + 1

    def next_difficulty(difficulty, recall, grade)
      change = -@w[6] * (grade - 3)
      change *= recall + 0.1 if grade == 1
      moved = difficulty + (change * (10 - difficulty) / 9)

      ((REVERSION * initial_difficulty(4)) + ((1 - REVERSION) * moved)).clamp(DIFFICULTY)
    end
  end
end
