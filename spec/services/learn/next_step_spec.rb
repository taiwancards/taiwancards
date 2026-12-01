# frozen_string_literal: true

require "rails_helper"

RSpec.describe Learn::NextStep do
  def step_for(prefs) = described_class.new(create(:user, prefs:)).call

  def due!(user)
    word = create(:lexeme, kind: :word, text: "到期#{SecureRandom.hex(2)}")
    LexemeMemory.create!(
      user:,
      lexeme: word,
      facet: :recognition,
      state: :review,
      due_at: 1.hour.ago,
      activated_at: 2.days.ago
    )
  end

  it "never puts a pre-course lesson ahead of anything, in any goal" do
    %w[guided tocfl classes].each do |goal|
      expect(step_for("goal" => goal, "start_level" => "zero").kind).not_to(eq("starter"))
    end

    expect(step_for("goal" => "guided", "start_level" => "zero").kind).to(eq("zhuyin"))
  end

  it "offers course lesson 1 straight after the last pre-course lesson, not the sounds again" do
    use_starter_fixture
    user = create(:user, prefs: {"goal" => "guided", "start_level" => "zero"})
    finish_starter(user)
    allow_any_instance_of(Study::DailyLoad).to(receive(:reached?).and_return(false))

    expect(described_class.new(user).call).to(
      have_attributes(kind: "lesson", subject: Huayu::CourseLessons.lessons.first.slug)
    )
  end

  it "sends anyone with due cards to review before anything new" do
    user = create(:user, prefs: {"goal" => "guided", "level" => "3", "start_level" => "experienced"})
    due!(user)

    expect(described_class.new(user).call.kind).to(eq("review"))
  end

  it "offers an exam candidate the level's grammar once today's quota is in" do
    user = create(:user, prefs: {"goal" => "tocfl", "level" => "3"})
    StudyPlan.create!(user:, target_level: "A1", target_date: 60.days.from_now.to_date)
    allow_any_instance_of(Study::DailyLoad).to(receive(:reached?).and_return(true))

    step = described_class.new(user).call

    expect(step).to(have_attributes(kind: "grammar", subject: 3))
  end

  it "offers a B1 exam candidate the B1 grammar although the course ends at A2" do
    user = create(:user, prefs: {"goal" => "tocfl", "level" => "5"})
    StudyPlan.create!(user:, target_level: "B1", target_date: 60.days.from_now.to_date)
    allow_any_instance_of(Study::DailyLoad).to(receive(:reached?).and_return(true))

    expect(described_class.new(user).call).to(have_attributes(kind: "grammar", subject: 5))
  end

  it "sends a guided learner to the next course lesson up to A2" do
    allow_any_instance_of(Study::DailyLoad).to(receive(:reached?).and_return(true))

    step = step_for("goal" => "guided", "level" => "4", "start_level" => "experienced")

    expect(step).to(have_attributes(kind: "lesson", subject: Huayu::CourseLessons.lessons.first.slug))
  end

  it "sends a guided learner above A2 to graded reading instead of the course" do
    allow_any_instance_of(Study::DailyLoad).to(receive(:reached?).and_return(true))

    expect(step_for("goal" => "guided", "level" => "5", "start_level" => "experienced").kind).to(eq("graded"))
  end

  it "does not count the starter track or a TOCFL paper as a course lesson done today" do
    user = create(:user, prefs: {"goal" => "guided", "level" => "3", "start_level" => "experienced"})
    CourseCompletion.record(user:, slug: "tocfl:novice-reading-1", score: 1, total: 2)
    allow_any_instance_of(Study::DailyLoad).to(receive(:reached?).and_return(false))

    expect(described_class.new(user).call.kind).to(eq("lesson"))
  end

  it "recycles a class-goer's own deck when nothing is due or new" do
    user = create(:user, prefs: {"goal" => "classes"})
    deck = Collection.create!(kind: :manual, name: "Lesson 1", user:)
    word = create(:lexeme, kind: :word, text: "課本")
    deck.add_lexeme(word)
    LexemeMemory.create!(
      user:,
      lexeme: word,
      facet: :recognition,
      state: :review,
      due_at: 3.days.from_now,
      activated_at: 2.days.ago
    )

    expect(described_class.new(user).call).to(have_attributes(kind: "practice", subject: deck.id))
  end

  it "asks a class-goer without decks to add words" do
    expect(step_for("goal" => "classes").kind).to(eq("add_words"))
  end
end
