# frozen_string_literal: true

module Fsrs
  class Scheduler
    DAY = 86_400.0
    TOLERANCE = 1e-6
    RATINGS = {again: 1, hard: 2, good: 3, easy: 4}.freeze
    FUZZ_RANGES = [
      {start: 2.5, finish: 7.0, factor: 0.15},
      {start: 7.0, finish: 20.0, factor: 0.1},
      {start: 20.0, finish: Float::INFINITY, factor: 0.05}
    ].freeze

    Result = Data.define(
      :state,
      :step,
      :stability,
      :slow_stability,
      :fast_stability,
      :difficulty,
      :due_at,
      :interval_days
    )

    def initialize(parameters: Parameters.default, rng: Random.new)
      @parameters = parameters
      @model = Model.new(parameters.weights)
      @rng = rng
    end

    def review(
      state:,
      step:,
      stability:,
      difficulty:,
      last_reviewed_at:,
      rating:,
      now:,
      slow_stability: nil,
      fast_stability: nil
    )
      grade = RATINGS.fetch(rating.to_sym)
      state = state.to_sym
      state = :learning if state == :unseen
      memory = next_memory(
        restore(stability:, slow_stability:, fast_stability:, difficulty:),
        last_reviewed_at,
        now,
        grade
      )
      next_state, next_step, interval_seconds = transition(state, step, memory, grade)

      interval_seconds = spread(interval_seconds) if next_state == :review

      Result.new(
        state: next_state,
        step: next_step,
        stability: @model.days_kept(memory),
        **memory.to_h,
        due_at: now + interval_seconds,
        interval_days: interval_seconds / DAY
      )
    end

    def restore(stability:, difficulty:, slow_stability: nil, fast_stability: nil)
      return if stability.nil? || difficulty.nil?

      memory = Model::Memory.new(slow_stability:, fast_stability:, difficulty:) if slow_stability && fast_stability

      memory && describes?(memory, stability) ? memory : @model.lasting(stability, difficulty)
    end

    def interval_days(memory)
      @model.interval(memory, @parameters.desired_retention).round.clamp(1, @parameters.maximum_interval)
    end

    def due_after(memory, reviewed_at) = reviewed_at + spread(review_interval_seconds(memory))

    private

    def describes?(memory, stability)
      (@model.days_kept(memory) - stability).abs <= stability * TOLERANCE
    end

    def spread(seconds) = @parameters.enable_fuzzing ? fuzz(seconds / DAY) * DAY : seconds

    def next_memory(memory, last_reviewed_at, now, grade)
      return @model.first(grade) if memory.nil?

      days = last_reviewed_at ? (now - last_reviewed_at) / DAY : 0.0
      @model.next(memory, days, grade)
    end

    def transition(state, step, memory, grade)
      case state
      when :learning
        step_transition(@parameters.learning_steps, :learning, step, memory, grade)
      when :relearning
        step_transition(@parameters.relearning_steps, :relearning, step, memory, grade)
      when :review
        review_transition(memory, grade)
      end
    end

    def step_transition(steps, state, step, memory, grade)
      if steps.empty? || (step >= steps.length && grade >= RATINGS[:hard])
        return [:review, 0, review_interval_seconds(memory)]
      end

      case grade
      when RATINGS[:again]
        [state, 0, steps[0] * 60.0]
      when RATINGS[:hard]
        seconds = if step.zero? && steps.length == 1
          steps[0] * 60.0 * 1.5
        elsif step.zero? && steps.length >= 2
          (steps[0] + steps[1]) * 60.0 / 2.0
        else
          steps[step] * 60.0
        end

        [state, step, seconds]
      when RATINGS[:good]
        if step + 1 == steps.length
          [:review, 0, review_interval_seconds(memory)]
        else
          [state, step + 1, steps[step + 1] * 60.0]
        end

      when RATINGS[:easy]
        [:review, 0, review_interval_seconds(memory)]
      end
    end

    def review_transition(memory, grade)
      if grade == RATINGS[:again] && @parameters.relearning_steps.any?
        [:relearning, 0, @parameters.relearning_steps[0] * 60.0]
      else
        [:review, 0, review_interval_seconds(memory)]
      end
    end

    def review_interval_seconds(memory) = interval_days(memory) * DAY

    def fuzz(interval_days)
      return interval_days.round if interval_days < 2.5

      delta = 1.0
      FUZZ_RANGES.each do |range|
        delta += range[:factor] * [[interval_days.to_f, range[:finish]].min - range[:start], 0.0].max
      end

      min_ivl = [2, (interval_days - delta).round(half: :even)].max
      max_ivl = [(interval_days + delta).round(half: :even), @parameters.maximum_interval].min
      min_ivl = [min_ivl, max_ivl].min
      min_ivl + (@rng.rand * (max_ivl - min_ivl + 1)).floor
    end
  end
end
