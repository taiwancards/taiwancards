# frozen_string_literal: true

require "rails_helper"

RSpec.describe "A started lesson row" do
  let(:user) { create(:user) }

  before { use_course_fixture(CourseTasksFixture::DATA) }

  def started(slug) = CourseCompletion.create!(user:, slug:, total: 6, answers: {"x" => true})

  it "sits in the started scope, never in the finished one" do
    started("hello")
    CourseCompletion.record(user:, slug: "where-from", score: 1, total: 1)

    expect(CourseCompletion.started.pluck(:slug)).to(eq(["hello"]))
    expect(CourseCompletion.finished.pluck(:slug)).to(eq(["where-from"]))
  end

  it "does not pass a pre-course lesson" do
    use_starter_fixture
    lesson = Huayu::StarterTrack.lessons.first
    started(Learn::Starter.slug_for(lesson))

    expect(Learn::Starter.new(user).send(:completed)).to(be_empty)
  end

  it "does not count a learner as having saved anything in the funnel" do
    started("hello")
    learner = Admin::Funnel.new.doors.sum(&:saved)

    CourseCompletion.find_by(user:, slug: "hello").update!(completed_at: Time.current)
    expect(Admin::Funnel.new.doors.sum(&:saved)).to(eq(learner + 1))
  end

  it "does not put the lesson's words into the daily cards" do
    started("hello")
    set = Study::CardSet.new(user:)

    expect(set.send(:lesson_word_ids, 10, [])).to(be_empty)
  end
end
