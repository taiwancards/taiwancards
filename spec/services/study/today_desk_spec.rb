# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::TodayDesk do
  let(:user) { create(:user) }
  let(:now) { Time.current }

  def memories!(count, facet: :recognition, state: :review, due_at: now - 1.hour)
    words = Array.new(count) { |index| create(:lexeme, kind: :word, text: "詞#{index}#{SecureRandom.hex(2)}") }
    words.each { |word| LexemeMemory.create!(user:, lexeme: word, facet:, state:, due_at:, activated_at: 2.days.ago) }
  end

  it "counts every due card of a word, and none that is unseen, not yet due or outside the swipe facets" do
    word = memories!(1).first
    LexemeMemory.create!(
      user:,
      lexeme: word,
      facet: :listening,
      state: :review,
      due_at: now - 1.hour,
      activated_at: 2.days.ago
    )
    LexemeMemory.create!(
      user:,
      lexeme: word,
      facet: :tone,
      state: :review,
      due_at: now - 1.hour,
      activated_at: 2.days.ago
    )
    memories!(1, state: :unseen)
    memories!(1, due_at: now + 1.day)

    expect(described_class.new(user, now:).summary[:due]).to(eq(2))
  end

  it "reports the new words still allowed today" do
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(4))

    expect(described_class.new(user, now:).summary).to(include(new: 4))
  end

  it "flags a pile of due cards past the threshold" do
    memories!(Study::DailyLoad.new(user).review_limit)
    expect(described_class.new(user, now:).summary).to(include(overloaded: false))

    memories!(1)
    expect(described_class.new(user, now:).summary).to(include(due: 150, waiting: 151, overloaded: true))
  end
end
