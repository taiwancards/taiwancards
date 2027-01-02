# frozen_string_literal: true

require "rails_helper"

RSpec.describe Lexemes::KnownMarker do
  let(:user) { create(:user) }
  let(:now) { Time.current.change(usec: 0) }
  let(:marker) { described_class.new(user, now:) }

  def memory(lexeme, facet = :recognition) = LexemeMemory.find_by(user:, lexeme:, facet:)

  it "puts new words into distant review for meaning and reading" do
    lexeme = create(:lexeme)

    expect(marker.call([lexeme])).to(eq(marked: 2, lexemes: 1))
    expect(LexemeMemory.where(user:, lexeme:).pluck(:facet)).to(match_array(%w[recognition reading]))
    expect(memory(lexeme)).to(
      have_attributes(
        state: "review",
        reps: 1,
        lapses: 0,
        activated_at: now,
        last_reviewed_at: now,
        due_at: now + described_class::FIRST_DUE_DAY.days
      )
    )
    expect(memory(lexeme).stability).to(be_between(51, 69))
  end

  it "only moves the date of a word already in study" do
    lexeme = create(:lexeme)
    LexemeMemory.create!(user:, lexeme:, facet: :recognition, state: :review, reps: 7, stability: 5, due_at: now)

    marker.call([lexeme])

    expect(memory(lexeme)).to(
      have_attributes(
        reps: 7,
        stability: described_class::BASE_STABILITY,
        due_at: now + described_class::FIRST_DUE_DAY.days
      )
    )
  end

  it "leaves a word that is due even later" do
    lexeme = create(:lexeme)
    later = now + 400.days
    LexemeMemory.create!(user:, lexeme:, facet: :recognition, state: :review, reps: 7, stability: 300, due_at: later)

    expect(marker.call([lexeme])[:marked]).to(eq(1))
    expect(memory(lexeme)).to(have_attributes(stability: 300, due_at: later))
  end

  it "does not touch the memory of another learner" do
    lexeme = create(:lexeme)
    other = LexemeMemory.create!(user: create(:user), lexeme:, facet: :recognition, state: :unseen)

    marker.call([lexeme])

    expect(other.reload).to(be_state_unseen)
  end

  it "marks the meaning alone and leaves the reading to be learned" do
    lexeme = create(:lexeme)

    expect(marker.know_meaning([lexeme])).to(eq(marked: 1, lexemes: 1))
    expect(memory(lexeme)).to(be_state_review)
    expect(memory(lexeme, :reading)).to(have_attributes(state: "unseen", reps: 0, due_at: nil, activated_at: now))
  end

  it "takes back a reading that was only assumed, never one the learner has answered" do
    assumed, answered = create_list(:lexeme, 2)
    marker.call([assumed, answered])
    learned = memory(answered, :reading)
    LexemeReview.create!(
      lexeme_memory: learned,
      lexeme: answered,
      user:,
      facet: :reading,
      rating: 3,
      reviewed_at: now,
      state_before: LexemeMemory.states[:review]
    )

    marker.know_meaning([assumed, answered])

    expect(memory(assumed, :reading)).to(have_attributes(state: "unseen", stability: nil, due_at: nil))
    expect(memory(answered, :reading)).to(have_attributes(state: "review", stability: learned.stability))
  end

  it "runs a constant number of queries whatever the batch size" do
    small = create_list(:lexeme, 2)
    large = create_list(:lexeme, 20)
    marker.call([create(:lexeme)])

    for_small = count_queries { marker.call(small) }.count
    for_large = count_queries { marker.call(large) }.count

    expect(for_large).to(eq(for_small))
  end
end
