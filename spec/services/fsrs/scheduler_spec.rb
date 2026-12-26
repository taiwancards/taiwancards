# frozen_string_literal: true

require "rails_helper"

RSpec.describe Fsrs::Scheduler do
  let(:start_time) { Time.utc(2022, 11, 29, 12, 30, 0) }

  def blank_memory
    {state: :unseen, step: 0, stability: nil, difficulty: nil, last_reviewed_at: nil}
  end

  def apply(scheduler, memory, rating, now)
    result = scheduler.review(**memory, rating:, now:)
    [
      {
        state: result.state,
        step: result.step,
        stability: result.stability,
        slow_stability: result.slow_stability,
        fast_stability: result.fast_stability,
        difficulty: result.difficulty,
        last_reviewed_at: now
      },
      result
    ]
  end

  def unfuzzed(**overrides)
    described_class.new(
      parameters: Fsrs::Parameters.default(enable_fuzzing: false, **overrides)
    )
  end

  def seasoned(scheduler, rating, stability: 20.0)
    scheduler.review(
      state: :review,
      step: 0,
      stability:,
      difficulty: 5.0,
      last_reviewed_at: start_time - (20 * 86_400),
      rating:,
      now: start_time
    )
  end

  it "gives a word answered well longer and longer rests, up to a year" do
    scheduler = unfuzzed
    memory = blank_memory
    now = start_time
    intervals = []

    7.times do
      memory, result = apply(scheduler, memory, :good, now)
      intervals << result.interval_days.floor
      now = result.due_at
    end

    expect(intervals).to(eq([0, 10, 43, 143, 365, 365, 365]))
  end

  it "asks more often the more a learner wants to keep" do
    calm, steady, exam = [0.87, 0.9, 0.95].map { |share|
      seasoned(unfuzzed(desired_retention: share), :good).interval_days
    }

    expect(calm).to(be > steady)
    expect(steady).to(be > exam)
  end

  it "clamps difficulty at 1.0 after repeated same-day easy reviews" do
    scheduler = described_class.new(parameters: Fsrs::Parameters.default(enable_fuzzing: false))
    memory = blank_memory
    result = nil

    10.times do |i|
      now = start_time + (i / 1_000_000.0)
      memory, result = apply(scheduler, memory, :easy, now)
    end

    expect(result.difficulty).to(eq(1.0))
  end

  it "moves a review card into relearning on again" do
    scheduler = described_class.new(parameters: Fsrs::Parameters.default(enable_fuzzing: false))
    result = scheduler.review(
      state: :review,
      step: 0,
      stability: 20.0,
      difficulty: 5.0,
      last_reviewed_at: start_time - (20 * 86_400),
      rating: :again,
      now: start_time
    )

    expect(result.state).to(eq(:relearning))
    expect(result.due_at).to(eq(start_time + (10 * 60)))
  end

  it "keeps fuzzed intervals within the documented range" do
    scheduler = described_class.new(
      parameters: Fsrs::Parameters.default(enable_fuzzing: true),
      rng: Random.new(42)
    )
    result = scheduler.review(
      state: :review,
      step: 0,
      stability: 30.0,
      difficulty: 5.0,
      last_reviewed_at: start_time - (30 * 86_400),
      rating: :good,
      now: start_time
    )

    unfuzzed = described_class.new(parameters: Fsrs::Parameters.default(enable_fuzzing: false)).review(
      state: :review,
      step: 0,
      stability: 30.0,
      difficulty: 5.0,
      last_reviewed_at: start_time - (30 * 86_400),
      rating: :good,
      now: start_time
    )
    base_days = unfuzzed.interval_days
    delta = 1.0 + (0.15 * 4.5) + (0.1 * 13.0) + (0.05 * (base_days - 20.0))

    expect(result.interval_days).to(be_between((base_days - delta - 1).floor, (base_days + delta + 1).ceil))
  end

  it "keeps a new card rated hard on its first step, due halfway between the first two steps" do
    parameters = Fsrs::Parameters.default(enable_fuzzing: false)
    first, second = parameters.learning_steps

    result = described_class.new(parameters:).review(**blank_memory, rating: :hard, now: start_time)

    expect(result.state).to(eq(:learning))
    expect(result.step).to(eq(0))
    expect(result.due_at).to(eq(start_time + ((first + second) * 60 / 2.0)))
  end

  it "stretches the only step by half for a new card rated hard" do
    result = unfuzzed(learning_steps: [5]).review(**blank_memory, rating: :hard, now: start_time)

    expect(result.state).to(eq(:learning))
    expect(result.due_at).to(eq(start_time + (5 * 60 * 1.5)))
  end

  it "graduates a new card rated easy straight to review" do
    result = unfuzzed.review(**blank_memory, rating: :easy, now: start_time)

    expect(result.state).to(eq(:review))
    expect(result.interval_days).to(be >= 1)
  end

  it "spaces a reviewed card further the easier it was recalled" do
    scheduler = unfuzzed
    hard, good, easy = %i[hard good easy].map { |rating| seasoned(scheduler, rating) }

    expect(hard.interval_days).to(be < good.interval_days)
    expect(good.interval_days).to(be < easy.interval_days)
    expect(hard.stability).to(be < good.stability)
    expect(good.stability).to(be < easy.stability)
  end

  it "graduates on the first review when there are no learning steps" do
    result = unfuzzed(learning_steps: []).review(**blank_memory, rating: :again, now: start_time)

    expect(result.state).to(eq(:review))
    expect(result.interval_days).to(be >= 1)
  end

  it "never schedules a card past the maximum interval" do
    scheduler = unfuzzed(maximum_interval: 30)

    expect(seasoned(scheduler, :good, stability: 1000.0).interval_days).to(eq(30))
  end

  it "trusts the days a card is kept over parts that no longer describe them" do
    scheduler = described_class.new
    kept = Fsrs::Model.new.lasting(120.0, 5.0)

    expect(scheduler.restore(stability: 120.0, **kept.to_h)).to eq(kept)
    expect(scheduler.restore(stability: 1.5, **kept.to_h)).to eq(Fsrs::Model.new.lasting(1.5, 5.0))
  end
end
