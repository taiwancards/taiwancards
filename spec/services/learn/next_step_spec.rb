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

  it "sends a guided beginner to the next pre-course lesson while the pre-course is underway" do
    use_starter_fixture
    user = create(:user, prefs: {"goal" => "guided", "start_level" => "zero"})
    due!(user)

    expect(described_class.new(user).call).to(have_attributes(kind: "starter", subject: "hello"))

    finish_starter(user, "hello")

    expect(described_class.new(user).call).to(have_attributes(kind: "starter", subject: "goodbye"))
  end

  it "keeps the pre-course out of the exam and class layouts" do
    use_starter_fixture

    %w[tocfl classes].each do |goal|
      expect(step_for("goal" => goal, "start_level" => "zero").kind).not_to(eq("starter"))
    end
  end

  it "returns to the usual steps once the pre-course is skipped" do
    use_starter_fixture
    user = create(:user, prefs: {"goal" => "guided", "start_level" => "zero"})
    Learn::Starter.new(user).skip!
    due!(user)

    expect(described_class.new(user).call.kind).to(eq("review"))
  end

  it "treats a learner with no goal who came through a door as a class-goer, like the home screen does" do
    user = create(:user, prefs: {"entry_door" => "text", "language_chosen" => true})

    expect(Learn::Home.new(user).layout).to(eq("classes"))
    expect(described_class.new(user).call.kind).to(eq("add_words"))
  end

  it "offers course lesson 1 straight after the last pre-course lesson, not the sounds again" do
    use_starter_fixture
    user = create(:user, prefs: {"goal" => "guided", "start_level" => "zero"})
    finish_starter(user)
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(1))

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
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(0))

    step = described_class.new(user).call

    expect(step).to(have_attributes(kind: "grammar", subject: 3))
  end

  it "offers a B1 exam candidate the B1 grammar" do
    user = create(:user, prefs: {"goal" => "tocfl", "level" => "5"})
    StudyPlan.create!(user:, target_level: "B1", target_date: 60.days.from_now.to_date)
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(0))

    expect(described_class.new(user).call).to(have_attributes(kind: "grammar", subject: 5))
  end

  it "sends a guided learner to the next course lesson up to B1" do
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(0))

    step = step_for("goal" => "guided", "level" => "5", "start_level" => "experienced")

    expect(step).to(have_attributes(kind: "lesson", subject: Huayu::CourseLessons.lessons.first.slug))
  end

  it "sends a guided learner above B1 to graded reading instead of the course" do
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(0))

    expect(step_for("goal" => "guided", "level" => "6", "start_level" => "experienced").kind).to(eq("graded"))
  end

  it "does not count the starter track or a TOCFL paper as a course lesson done today" do
    user = create(:user, prefs: {"goal" => "guided", "level" => "3", "start_level" => "experienced"})
    CourseCompletion.record(user:, slug: "tocfl:novice-reading-1", score: 1, total: 2)
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(1))

    expect(described_class.new(user).call.kind).to(eq("lesson"))
  end

  it "does not send a learner who takes nothing new to study new cards" do
    user = create(
      :user,
      prefs: {
        "goal" => "guided",
        "level" => "3",
        "start_level" => "experienced",
        "study" => {"daily_new_limit" => 0}
      }
    )
    CourseCompletion.record(user:, slug: Huayu::CourseLessons.lessons.first.slug, score: 1, total: 1)

    expect(described_class.new(user).call.kind).not_to(eq("study"))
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
