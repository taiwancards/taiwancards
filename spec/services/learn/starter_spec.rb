# frozen_string_literal: true

require "rails_helper"

RSpec.describe Learn::Starter do
  before { use_starter_fixture }

  def learner(prefs = {}) = create(:user, prefs: {"goal" => "guided", "start_level" => "zero"}.merge(prefs))

  it "has no learner to ask about for a guest" do
    starter = described_class.new(nil)

    expect(starter.state).to(eq(:guest))
    expect(starter).not_to(be_underway)
    expect(starter.done_count).to(eq(0))
  end

  it "offers the first lesson to a learner who cannot read zhuyin yet" do
    starter = described_class.new(learner)

    expect(starter.state).to(eq(:offered))
    expect(starter.next_lesson.slug).to(eq("hello"))
  end

  it "counts a learner who has begun as in progress, k of n" do
    user = learner
    finish_starter(user, "hello")

    starter = described_class.new(user)

    expect(starter.state).to(eq(:in_progress))
    expect([starter.done_count, starter.total, starter.percent]).to(eq([1, 3, 33]))
    expect(starter.next_lesson.slug).to(eq("goodbye"))
  end

  it "is done once every lesson of the track is done" do
    user = learner
    finish_starter(user)

    expect(described_class.new(user).state).to(eq(:done))
  end

  it "counts only lessons that exist, so a stale row never shows lesson 20 of 13" do
    user = learner
    finish_starter(user, "hello", "gone", "long-gone")
    CourseCompletion.record(user:, slug: "hello", score: 1, total: 1)

    starter = described_class.new(user)

    expect([starter.done_count, starter.total]).to(eq([1, 3]))
    expect(starter.state).to(eq(:in_progress))
  end

  it "never offers the track to a learner who reads zhuyin or knows more" do
    expect(described_class.new(learner("start_level" => "zhuyin")).state).to(eq(:not_offered))
    expect(described_class.new(learner("start_level" => "characters")).state).to(eq(:not_offered))
    expect(described_class.new(learner("start_level" => "experienced", "level" => "3")).state).to(eq(:not_offered))
  end

  it "offers it to a learner coming from pinyin and to one who never stated a level" do
    expect(described_class.new(learner("start_level" => "phonetics", "level" => "phonetics")).state).to(eq(:offered))
    expect(described_class.new(create(:user, prefs: {"goal" => "classes"})).state).to(eq(:offered))
  end

  it "remembers a skip per learner and takes it back" do
    user = learner
    finish_starter(user, "hello")
    starter = described_class.new(user)

    starter.skip!
    expect(described_class.new(user.reload).state).to(eq(:skipped))

    described_class.new(user).restore!
    expect(described_class.new(user.reload).state).to(eq(:in_progress))
  end

  it "keeps a finished track done even after a skip" do
    user = learner
    finish_starter(user)
    described_class.new(user).skip!

    expect(described_class.new(user.reload).state).to(eq(:done))
  end

  it "is not offered when no track is loaded" do
    use_starter_fixture({"lessons" => []})

    expect(described_class.new(learner).state).to(eq(:not_offered))
  end
end
