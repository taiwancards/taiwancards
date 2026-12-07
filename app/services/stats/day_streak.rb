# frozen_string_literal: true

module Stats
  class DayStreak
    REST_TIERS = {90 => 4, 30 => 2}.freeze
    CLEAN_BETWEEN_RESTS = 7
    REST_WINDOW = 42
    RESTS_PER_WINDOW = 2

    Ahead = Data.define(:days, :rest)

    Streak = Data.define(:current, :since, :longest, :days, :state, :rests, :allowance, :ahead) do
      def done? = state == :done

      def rest_on?(date) = rests.include?(date)
    end

    Run = Data.define(:since, :last, :studied, :clean, :rests, :breaks) do
      def self.start(day) = new(since: day, last: day, studied: 1, clean: 1, rests: [], breaks: [])

      def missed_before(day) = (day - last).to_i - 1

      def gap_start = last + 1

      def recent_breaks = breaks.select { |first| first > gap_start - REST_WINDOW }

      def allowance
        return 0 if clean < CLEAN_BETWEEN_RESTS || recent_breaks.size >= RESTS_PER_WINDOW

        DayStreak.tier(studied)
      end

      def ahead
        if DayStreak.tier(studied).zero?
          return Ahead.new(days: REST_TIERS.keys.min - studied, rest: REST_TIERS.values.min)
        end

        if clean < CLEAN_BETWEEN_RESTS
          return Ahead.new(days: CLEAN_BETWEEN_RESTS - clean, rest: DayStreak.tier(studied))
        end

        if recent_breaks.size >= RESTS_PER_WINDOW
          days = (recent_breaks.min + REST_WINDOW - gap_start).to_i
          return Ahead.new(days:, rest: DayStreak.tier(studied + days))
        end

        threshold, rest = REST_TIERS.select { |tier, _| tier > studied }.min_by(&:first)
        threshold && Ahead.new(days: threshold - studied, rest:)
      end

      def extend_to(day)
        missed = missed_before(day)
        with(
          last: day,
          studied: studied + 1,
          clean: missed.zero? ? clean + 1 : 1,
          rests: rests + (gap_start...day).to_a,
          breaks: missed.zero? ? breaks : breaks + [gap_start]
        )
      end
    end

    def self.tier(studied) = REST_TIERS.find { |threshold, _| studied >= threshold }&.last.to_i

    def initialize(days, today:)
      @days = days
      @today = today
    end

    def call
      runs = walk
      run = runs.last
      state = state_of(run)
      return none(runs) if state == :none

      missed = [run.missed_before(@today), 0].max
      Streak.new(
        current: run.studied,
        since: run.since,
        longest: longest(runs),
        days: @days.length,
        state:,
        rests: run.rests + (run.gap_start...@today).to_a,
        allowance: run.allowance - missed,
        ahead: state == :resting ? nil : run.ahead
      )
    end

    private

    def walk
      @days.each_with_object([]) do |day, runs|
        run = runs.last
        if run && run.missed_before(day) <= run.allowance
          runs[-1] = run.extend_to(day)
        else
          runs << Run.start(day)
        end
      end
    end

    def state_of(run)
      return :none unless run
      return :done if run.last >= @today

      missed = run.missed_before(@today)
      return :pending if missed.zero?
      return :resting if missed <= run.allowance

      :none
    end

    def longest(runs) = runs.map(&:studied).max.to_i

    def none(runs)
      Streak.new(
        current: 0,
        since: nil,
        longest: longest(runs),
        days: @days.length,
        state: :none,
        rests: [],
        allowance: 0,
        ahead: nil
      )
    end
  end
end
