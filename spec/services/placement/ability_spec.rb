# frozen_string_literal: true

require "rails_helper"

RSpec.describe Placement::Ability do
  def rows(grade, correct, count, guess: 0.25)
    Array.new(count) { {"grade" => grade, "correct" => correct, "guess" => guess} }
  end

  it "reaches the beginner grade when even the easiest items are missed" do
    estimate = described_class.call(rows(1, false, 6))

    expect(estimate.grade).to(eq(0))
  end

  it "reaches the top grade when the hardest items are answered" do
    estimate = described_class.call(rows(7, true, 6))

    expect(estimate.grade).to(eq(7))
  end

  it "lets a handful of answers decide the level" do
    estimate = described_class.call(rows(5, true, 4) + rows(7, false, 4))

    expect(estimate.grade).to(be_between(5, 6))
  end

  it "learns more from a right answer that could not be guessed" do
    guessable = described_class.call(rows(4, true, 3, guess: 0.5))
    certain = described_class.call(rows(4, true, 3, guess: 0.25))

    expect(certain.theta).to(be > guessable.theta)
  end

  it "grows more certain the more answers it has seen" do
    vague = described_class.call(rows(4, true, 1) + rows(5, false, 1))
    sure = described_class.call(rows(4, true, 6) + rows(5, false, 6))

    expect(sure.error).to(be < vague.error)
  end

  it "offers a cautious grade one error below the estimate" do
    estimate = described_class.call(rows(3, true, 2) + rows(4, false, 2))

    expect(estimate.cautious_grade).to(eq(described_class.band(estimate.theta - estimate.error)[:grade]))
    expect(estimate.cautious_grade).to(be <= estimate.grade)
  end
end
