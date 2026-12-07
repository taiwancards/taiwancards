# frozen_string_literal: true

module Placement
  class Plan
    STAGE_ONE = 8
    MAX_TOTAL = 44
    MIN_PER_AXIS = 4
    MAX_PER_AXIS = 8
    STOP_ERROR = 0.3
    AXIS_SIGMA = 1.5
    FIRST_STEP = 2
    DEAD_END = 2
    MIN_SKILL_ANSWERS = 3

    CORE = %w[listening listening_sentences lexis characters sentences grammar replies].freeze
    DIAGNOSTIC = {"tones" => 2, "syllables" => 2, "script" => 3, "taiwan" => 2, "traditional" => 3}.freeze
    ORDER = (CORE + DIAGNOSTIC.keys).freeze
    TOP_GRADE = {"replies" => ItemBank::STAGES.values.max}.freeze
    OPENING = {true => %w[lexis listening], false => %w[listening listening_sentences]}.freeze

    SKILLS = {
      "listening" => %w[listening listening_sentences],
      "reading" => %w[lexis sentences],
      "characters" => %w[characters],
      "grammar" => %w[grammar replies]
    }.freeze

    SIDES = {"reading" => %w[lexis characters], "listening" => %w[listening listening_sentences]}.freeze

    Step = Data.define(:action, :axis, :grade) do
      def initialize(action:, axis: nil, grade: nil) = super
    end

    def self.grades_for(axis) = 1..TOP_GRADE.fetch(axis, Ability::MAX_GRADE)

    def initialize(intake, asked, stage: 1, closed: [])
      @intake = intake
      @asked = Array(asked).map { |row| row.to_h.stringify_keys }
      @stage = stage
      @closed = Array(closed)
    end

    def next_step(skip: [])
      @stage == 1 ? opening_step(Array(skip)) : refining_step(Array(skip))
    end

    def estimate
      @estimate ||= Ability.call(core_rows)
    end

    def beginner?
      easiest = @asked.select { |row| row["grade"].to_i == 1 }
      estimate.grade.zero? && easiest.count { |row| row["correct"] } <= easiest.length * Ability::DEFAULT_GUESS
    end

    def progress
      answered = @asked.length
      return [answered + 1, STAGE_ONE] if @stage == 1

      [answered + 1, (answered + 1 + owed).clamp(answered + 1, MAX_TOTAL)]
    end

    def outcome
      {
        "stage" => @stage,
        "theta" => estimate.theta,
        "error" => estimate.error,
        "grade" => estimate.grade,
        "position" => estimate.position,
        "suggested" => estimate.cautious_grade,
        "skills" => skills,
        "sides" => sides,
        "diagnostics" => diagnostics
      }
    end

    private

    def opening_step(skip)
      rows = rows_of_stage(1)
      return Step.new(action: :estimate) if rows.length >= STAGE_ONE

      pair = OPENING.fetch(@intake.reads?)
      usable = pair - skip - @closed
      return Step.new(action: :estimate) if usable.empty?

      preferred = pair[rows.length % 2]
      Step.new(action: :ask, axis: usable.include?(preferred) ? preferred : usable.first, grade: staircase(rows))
    end

    def staircase(rows)
      grade = @intake.prior.clamp(1, Ability::MAX_GRADE)
      direction = nil
      reversed = false

      rows.each do |row|
        up = row["correct"] ? true : false
        reversed ||= !direction.nil? && direction != up
        direction = up
        step = reversed ? 1 : FIRST_STEP
        grade = (row["grade"].to_i + (up ? step : -step)).clamp(1, Ability::MAX_GRADE)
      end

      grade
    end

    def refining_step(skip)
      return Step.new(action: :finish) if @asked.length >= MAX_TOTAL

      open = open_axes - skip
      core = open & CORE
      due = open.select { |axis| count(axis) < target(axis) }
      return ask(due.min_by { |axis| [count(axis).fdiv(target(axis)), ORDER.index(axis)] }) if due.any?
      return Step.new(action: :finish) if core.empty? || stable?

      ask(core.max_by { |axis| [axis_estimate(axis).error, -ORDER.index(axis)] })
    end

    def ask(axis) = Step.new(action: :ask, axis:, grade: grade_for(axis))

    def stable? = estimate.error < STOP_ERROR

    def owed
      due = open_axes.sum { |axis| [target(axis) - count(axis), 0].max }
      due.zero? && !stable? ? 2 : due
    end

    def target(axis) = DIAGNOSTIC.fetch(axis, MIN_PER_AXIS)

    def cap(axis) = DIAGNOSTIC.fetch(axis, MAX_PER_AXIS)

    def open_axes
      @open_axes ||= (@intake.axes - @closed).reject { |axis|
        count(axis) >= cap(axis) || dead_end?(axis) || ceiling?(axis)
      }
    end

    def dead_end?(axis)
      floor = self.class.grades_for(axis).min
      rows = rows_for(axis).select { |row| row["grade"].to_i == floor }
      rows.none? { |row| row["correct"] } && rows.length >= DEAD_END
    end

    def ceiling?(axis)
      top = self.class.grades_for(axis).max
      return false if top == Ability::MAX_GRADE

      rows = rows_for(axis).select { |row| row["grade"].to_i == top }
      rows.length >= 2 && rows.all? { |row| row["correct"] }
    end

    def grade_for(axis)
      range = self.class.grades_for(axis)
      return estimate.grade.clamp(range) unless CORE.include?(axis)

      theta = axis_estimate(axis).theta
      grade = count(axis).odd? ? theta.floor + 1 : theta.round
      grade.clamp(range)
    end

    def axis_estimate(axis)
      (@axis_estimates ||= {})[axis] ||= Ability.call(rows_for(axis), center: opening_center, sigma: AXIS_SIGMA)
    end

    def opening_center
      @opening_center ||= Ability.call(rows_of_stage(1).select { |row| CORE.include?(row["axis"]) }).theta
    end

    def skills
      SKILLS
        .filter_map { |name, axes|
          rows = axes.flat_map { |axis| rows_for(axis) }
          next if rows.length < MIN_SKILL_ANSWERS

          found = Ability.call(rows, center: opening_center, sigma: AXIS_SIGMA)
          [name, {"grade" => found.grade, "count" => rows.length}]
        }
        .to_h
    end

    def sides
      SIDES
        .filter_map { |name, axes|
          rows = axes.flat_map { |axis| rows_for(axis) }
          next if rows.length < MIN_SKILL_ANSWERS

          [name, Ability.call(rows, center: opening_center, sigma: AXIS_SIGMA).cautious_grade]
        }
        .to_h
    end

    def diagnostics
      DIAGNOSTIC
        .keys
        .filter_map { |axis|
          rows = rows_for(axis)
          [axis, rows.count { |row| row["correct"] }.fdiv(rows.length)] if rows.any?
        }
        .to_h
    end

    def count(axis) = rows_for(axis).length

    def rows_for(axis) = (@rows_for ||= @asked.group_by { |row| row["axis"] })[axis] || []

    def rows_of_stage(stage) = @asked.select { |row| row["stage"].to_i.clamp(1, 2) == stage }

    def core_rows = @core_rows ||= @asked.select { |row| CORE.include?(row["axis"]) }
  end
end
