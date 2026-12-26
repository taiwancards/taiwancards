# frozen_string_literal: true

require "rails_helper"

RSpec.describe Fsrs::Replay do
  let(:user) { create(:user) }
  let(:lexeme) { create(:lexeme) }
  let(:start) { Time.utc(2026, 9, 1, 12) }
  let(:model) { Fsrs::Model.new }

  def studied(history, **memory)
    record = LexemeMemory.create!(user:, lexeme:, facet: :recognition, state: :review, activated_at: start, **memory)
    history.each { |review| record.lexeme_reviews.create!(user:, lexeme:, facet: :recognition, **review) }
    record
  end

  it "rebuilds the memory from the answers and moves the date the scheduler had set" do
    due = start + 13.days
    memory = studied(
      [
        {reviewed_at: start, rating: 3, state_before: 0, stability_after: 2.3, due_after: start + 600},
        {reviewed_at: start + 2.days, rating: 3, elapsed_days: 2.0, stability_before: 2.3, stability_after: 11.0,
         due_after: due}
      ],
      stability: 11.0,
      difficulty: 2.1,
      last_reviewed_at: start + 2.days,
      due_at: due
    )

    described_class.new.call
    expected = model.next(model.first(3), 2.0, 3)

    expect(memory.reload.slow_stability).to be_within(1e-9).of(expected.slow_stability)
    expect(memory.fast_stability).to be_within(1e-9).of(expected.fast_stability)
    expect(memory.stability).to be_within(1e-6).of(model.days_kept(expected))
    expect(memory.due_at).to be > due
    expect(memory).to have_attributes(state: "review", reps: 0, last_reviewed_at: start + 2.days)
  end

  it "keeps a date that somebody else chose" do
    memory = studied(
      [{reviewed_at: start, rating: 4, state_before: 0, stability_after: 8.3, due_after: start + 8.days}],
      stability: 8.3,
      difficulty: 1.0,
      last_reviewed_at: start,
      due_at: start + 1.day
    )

    described_class.new.call

    expect(memory.reload.due_at).to eq(start + 1.day)
    expect(memory.slow_stability).to be_present
  end

  it "starts from the placement of a word known before the first answer" do
    memory = studied(
      [
        {
          reviewed_at: start,
          rating: 3,
          elapsed_days: 20.0,
          stability_before: 45.0,
          difficulty_before: 5.0,
          stability_after: 90.0,
          due_after: start + 90.days
        }
      ],
      stability: 90.0,
      difficulty: 5.0,
      last_reviewed_at: start,
      due_at: start + 90.days
    )

    described_class.new.call

    expect(memory.reload.slow_stability).to be_within(1e-6).of(model.next(model.lasting(45.0, 5.0), 20.0,
                                                                          3).slow_stability)
  end

  it "leaves alone a memory that was not set by an answer" do
    memory = studied(
      [{reviewed_at: start, rating: 3, state_before: 0, stability_after: 2.3, due_after: start + 600}],
      stability: 60.0,
      difficulty: 4.0,
      last_reviewed_at: start,
      due_at: start + 30.days
    )

    expect { described_class.new.call }.not_to(change { memory.reload.attributes })
  end

  it "starts again from the point where something else changed the memory" do
    memory = studied(
      [
        {reviewed_at: start, rating: 3, state_before: 0, stability_after: 2.3, due_after: start + 600},
        {
          reviewed_at: start + 30.days,
          rating: 3,
          elapsed_days: 30.0,
          stability_before: 60.0,
          difficulty_before: 4.0,
          stability_after: 110.0,
          due_after: start + 140.days
        }
      ],
      stability: 110.0,
      difficulty: 4.0,
      last_reviewed_at: start + 30.days,
      due_at: start + 140.days
    )

    described_class.new.call

    expected = model.next(model.lasting(60.0, 4.0), 30.0, 3)
    expect(memory.reload.slow_stability).to be_within(1e-6).of(expected.slow_stability)
    expect(memory.stability).to be > 60
  end

  it "keeps a history that does not say what the memory was before the answers" do
    due = start + 53.days
    memory = studied(
      [
        {reviewed_at: start, rating: 3, stability_after: 2.3, due_after: start + 600},
        {reviewed_at: start + 10.days, rating: 3, stability_after: 43.0, due_after: due}
      ],
      stability: 43.0,
      difficulty: 2.1,
      last_reviewed_at: start + 10.days,
      due_at: due
    )

    expect { described_class.new.call }.not_to(change { memory.reload.attributes })
  end
end
