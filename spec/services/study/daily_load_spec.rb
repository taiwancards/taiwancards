# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::DailyLoad do
  let(:user) { create(:user) }
  let(:lexemes) { Array.new(6) { |index| create(:lexeme, kind: :word, text: "額度#{index}") } }

  def review(lexeme, at:, state_before: LexemeMemory.states[:unseen], facet: :recognition)
    memory = LexemeMemory.find_or_create_by!(lexeme:, user:, facet:) { |fresh| fresh.activated_at = at }
    LexemeReview.create!(
      lexeme_memory: memory,
      lexeme:,
      user:,
      facet:,
      rating: 3,
      reviewed_at: at,
      state_before:
    )
  end

  def limit(value)
    user.write_prefs("study" => {"daily_new_limit" => value})
    user.save!
  end

  before { limit(2) }

  it "counts the words seen for the first time ever today" do
    review(lexemes[0], at: Time.current)
    review(lexemes[1], at: Time.current, state_before: LexemeMemory.states[:review])
    review(lexemes[2], at: 2.days.ago)
    review(lexemes[3], at: 2.days.ago)
    review(lexemes[3], at: Time.current, state_before: LexemeMemory.states[:unseen], facet: :reading)

    load = described_class.new(user)

    expect(load.new_today).to(eq(1))
    expect(load.reviews_today).to(eq(3))
  end

  it "does not count a further card of a word that was marked as known without a review" do
    LexemeMemory.create!(
      lexeme: lexemes[0],
      user:,
      facet: :recognition,
      state: :review,
      reps: 1,
      stability: 60,
      activated_at: 3.days.ago
    )
    review(lexemes[0], at: Time.current, facet: :listening)

    expect(described_class.new(user).new_today).to(eq(0))
  end

  it "reports the allowance as reached once the daily new-word setting is met" do
    2.times { |index| review(lexemes[index], at: Time.current) }

    load = described_class.new(user)

    expect(load.quota).to(eq(2))
    expect(load.remaining).to(eq(0))
    expect(load).to(be_reached)
    expect(load.multiple).to(eq(1))
    expect(load).not_to(be_overreaching)
  end

  it "warns once the day runs to twice the allowance" do
    4.times { |index| review(lexemes[index], at: Time.current) }

    load = described_class.new(user)

    expect(load.multiple).to(eq(2))
    expect(load).to(be_overreaching)
  end

  it "stays quiet below the allowance" do
    review(lexemes[0], at: Time.current)

    load = described_class.new(user)

    expect(load).not_to(be_reached)
    expect(load.remaining).to(eq(1))
  end

  it "follows the person's own setting, not the installation default nor the sitting size" do
    other = create(:user)
    other.write_prefs("study" => {"daily_new_limit" => 40, "session_size" => 5})
    other.save!

    expect(described_class.new(other).quota).to(eq(40))
    expect(described_class.new(create(:user)).quota).to(eq(Setting.instance.daily_new_limit))
  end

  it "takes the larger of the plan's daily quota and the setting, unless the setting is zero" do
    words = Array.new(10) { |index| create(:lexeme, kind: :word, text: "計畫#{index}") }
    Collection
      .create!(kind: :tocfl, name: "TOCFL Novice 1", level_tag: "Novice1", position: 0)
      .add_lexemes(words.map(&:id))
    StudyPlan.create!(user:, target_level: "Novice1", target_date: 2.days.from_now.to_date)

    quotas = [2, 8, 0].map do |value|
      limit(value)
      described_class.new(user.reload).quota
    end

    expect(quotas).to(eq([5, 8, 0]))
  end

  it "treats a setting of zero as no new words at all, without calling the day's set done" do
    limit(0)
    review(lexemes[0], at: Time.current)

    load = described_class.new(user)

    expect(load.remaining).to(eq(0))
    expect(load).not_to(be_reached)
    expect(load).not_to(be_overreaching)
  end

  describe "the daily review limit" do
    let(:reviewed) { LexemeMemory.states[:review] }

    before do
      user.write_prefs("study" => {"daily_new_limit" => 10, "daily_review_limit" => 10})
      user.save!
    end

    def waiting(count)
      count.times do |index|
        lexeme = create(:lexeme, kind: :word, text: "待#{index}")
        LexemeMemory.create!(lexeme:, user:, facet: :recognition, state: :review, stability: 5,
                             activated_at: 9.days.ago, due_at: 1.day.ago)
      end
    end

    it "counts only repeated cards against the limit" do
      review(lexemes[0], at: Time.current)
      review(lexemes[1], at: Time.current, state_before: reviewed)
      review(lexemes[2], at: 2.days.ago, state_before: reviewed)

      expect(described_class.new(user)).to(have_attributes(repeats_today: 1, reviews_left: 9, reviews_reached?: false))
    end

    it "halves the new words while more has piled up than fits into a day" do
      waiting(10)
      expect(described_class.new(user).quota).to(eq(10))

      waiting_more = create(:lexeme, kind: :word, text: "再一")
      LexemeMemory.create!(lexeme: waiting_more, user:, facet: :recognition, state: :review, stability: 5,
                           activated_at: 9.days.ago, due_at: 1.day.ago)
      expect(described_class.new(user).quota).to(eq(5))
    end
  end
end
