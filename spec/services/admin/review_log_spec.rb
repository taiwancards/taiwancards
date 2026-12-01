# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::ReviewLog do
  let(:ann) { create(:user, email: "ann@example.com") }
  let(:bob) { create(:user, email: "bob@example.com") }
  let(:ren) { create(:lexeme, :character, text: "人") }
  let(:shu) { create(:lexeme, :character, text: "書") }
  let(:word) { create(:lexeme, text: "資料") }
  let(:monday) { Date.new(2026, 11, 9) }
  let(:tuesday) { Date.new(2026, 11, 10) }

  def review(user:, lexeme:, on:, rating: :good, facet: "recognition", minute: 0)
    memory = LexemeMemory.find_or_create_by!(user:, lexeme:, facet: LexemeMemory.facets.fetch(facet))
    LexemeReview.create!(
      lexeme_memory: memory,
      lexeme:,
      user:,
      facet: LexemeReview.facets.fetch(facet),
      rating: Fsrs::Scheduler::RATINGS.fetch(rating),
      reviewed_at: on.in_time_zone.change(hour: 12, min: minute),
      reviewed_on: on
    )
  end

  def load(log, limit: 10, offset: 0) = log.load(log.days.offset(offset).limit(limit))

  it "lists only the days with activity, newest first, with their totals" do
    review(user: ann, lexeme: ren, on: monday)
    review(user: ann, lexeme: ren, on: monday, rating: :again, minute: 5)
    review(user: bob, lexeme: shu, on: monday)
    review(user: bob, lexeme: word, on: monday + 3)

    log = described_class.new
    days = load(log).days

    expect(log.day_count).to(eq(2))
    expect(days.map(&:date)).to(eq([monday + 3, monday]))
    expect(days.last).to(have_attributes(learners: 2, reviews: 3, cards: 2))
  end

  it "groups a day by learner with the rating split, repeat counts and how each card went" do
    review(user: ann, lexeme: ren, on: monday, rating: :again)
    review(user: ann, lexeme: ren, on: monday, rating: :good, minute: 5)
    review(user: ann, lexeme: shu, on: monday, rating: :hard, minute: 10)
    review(user: ann, lexeme: word, on: monday, rating: :easy, minute: 15, facet: "writing")
    review(user: bob, lexeme: shu, on: monday)

    blocks = load(described_class.new).days.first.blocks

    expect(blocks.map(&:user)).to(eq([ann, bob]))
    first = blocks.first
    expect(first).to(have_attributes(reviews: 4, cards: 3, ratings: {again: 1, hard: 1, good: 1, easy: 1}))
    expect(first.swipes.map { |swipe| [swipe.card.text, swipe.times, swipe.outcome] }).to(
      eq([["人", 2, "failed"], ["書", 1, "hard"], ["資料", 1, "passed"]])
    )
    expect(first.swipes.last.facets).to(eq(["writing"]))
    expect(first.by_kind.transform_values { |swipes| swipes.map { |swipe| swipe.card.text } }).to(
      eq("character" => %w[人 書], "word" => %w[資料])
    )
  end

  it "keeps the learner's stamped day instead of the timestamp" do
    memory = LexemeMemory.create!(user: ann, lexeme: ren)
    LexemeReview.create!(
      lexeme_memory: memory,
      lexeme: ren,
      user: ann,
      rating: 3,
      reviewed_at: Time.utc(2026, 11, 10, 23, 30),
      reviewed_on: Date.new(2026, 11, 11)
    )

    expect(load(described_class.new).days.map(&:date)).to(eq([Date.new(2026, 11, 11)]))
  end

  it "puts every deleted account under one learner" do
    review(user: ann, lexeme: ren, on: monday)
    review(user: bob, lexeme: shu, on: monday)
    LexemeReview.where(user: [ann, bob]).update_all(user_id: nil)

    day = load(described_class.new).days.first
    expect(day.learners).to(eq(1))
    expect(day.blocks.size).to(eq(1))
    expect(day.blocks.first).to(be_deleted)
    expect(day.blocks.first.cards).to(eq(2))

    deleted = load(described_class.new(learner: described_class::DELETED))
    expect(deleted.days.first.blocks.first.reviews).to(eq(2))
    expect(deleted.summary.reviews).to(eq(2))
  end

  it "filters by date range, learner and facet" do
    review(user: ann, lexeme: ren, on: monday)
    review(user: ann, lexeme: shu, on: tuesday, facet: "writing")
    review(user: bob, lexeme: word, on: tuesday)
    review(user: bob, lexeme: ren, on: tuesday + 1)

    expect(load(described_class.new(from: tuesday, to: tuesday)).days.map(&:date)).to(eq([tuesday]))
    expect(load(described_class.new(learner: bob)).days.flat_map { |day| day.blocks.map(&:user) }.uniq).to(eq([bob]))
    expect(load(described_class.new(facet: "writing")).days.map(&:reviews)).to(eq([1]))
    expect(described_class.new(facet: "dancing").facet).to(be_nil)
    expect(described_class.new(from: tuesday).day_count).to(eq(2))
  end

  it "pages by day" do
    5.times { |n| review(user: ann, lexeme: ren, on: monday + n) }
    log = described_class.new

    expect(load(log, limit: 2).days.map(&:date)).to(eq([monday + 4, monday + 3]))
    expect(load(log, limit: 2, offset: 4).days.map(&:date)).to(eq([monday]))
  end

  it "sums up one learner with the cards swiped and failed most often" do
    review(user: ann, lexeme: ren, on: monday, rating: :again)
    review(user: ann, lexeme: ren, on: monday, minute: 5)
    review(user: ann, lexeme: ren, on: tuesday)
    review(user: ann, lexeme: shu, on: tuesday, rating: :again, minute: 5)
    review(user: ann, lexeme: shu, on: tuesday, rating: :again, minute: 10)
    review(user: ann, lexeme: word, on: tuesday + 2, minute: 10)
    review(user: bob, lexeme: word, on: tuesday)

    summary = load(described_class.new(learner: ann)).summary

    expect(summary).to(have_attributes(days: 3, first_on: monday, last_on: tuesday + 2, reviews: 6, cards: 3))
    expect(summary.frequent.map { |tally| [tally.card.text, tally.count] }).to(
      eq([["人", 3], ["書", 2], ["資料", 1]])
    )
    expect(summary.failed.map { |tally| [tally.card.text, tally.count] }).to(eq([["書", 2], ["人", 1]]))
    expect(load(described_class.new).summary).to(be_nil)
  end

  it "builds a page in a fixed number of queries however many learners and cards it holds" do
    review(user: ann, lexeme: ren, on: monday)
    small = count_queries { load(described_class.new) }

    others = create_list(:user, 3)
    cards = create_list(:lexeme, 4, :character)
    others.each { |user| cards.each_with_index { |card, n| review(user:, lexeme: card, on: monday - n) } }
    large = count_queries { load(described_class.new) }

    expect(large.count).to(eq(small.count))
  end

  it "offers the learners who have reviewed anything" do
    review(user: bob, lexeme: ren, on: monday)
    create(:user)

    expect(described_class.learners).to(eq([bob]))
    expect(described_class.deleted_reviews?).to(be(false))
  end
end
