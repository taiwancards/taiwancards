# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseProgress do
  let(:user) { create(:user) }
  let(:hello) { Huayu::CourseLessons.find("hello") }
  let(:where_from) { Huayu::CourseLessons.find("where-from") }

  before { use_course_fixture(CourseTasksFixture::DATA) }

  def progress = described_class.new(user)

  def finish(slug) = CourseCompletion.record(user:, slug:, score: 1, total: 1)

  def open(lesson, tab: "text", answers: {}) = CourseCompletion.progress(user:, lesson:, tab:, answers:)

  it "offers the first lesson not completed when nothing is started" do
    finish("hello")

    resume = progress.resume
    expect([resume.lesson.slug, resume.current?, resume.tab]).to(eq(["where-from", false, nil]))
  end

  it "offers the most recently touched started lesson with its tab and the tasks left" do
    travel_to(2.hours.ago) { open(where_from, tab: "words") }
    open(hello, tab: "exercises", answers: [hello.checks.first.key, hello.counted_keys.first].index_with(false))

    resume = progress.resume
    expect([resume.lesson.slug, resume.current?, resume.tab, resume.left]).to(eq(["hello", true, "exercises", 2]))

    travel_to(1.minute.from_now) { open(where_from, tab: "text") }
    expect(progress.resume).to(have_attributes(lesson: where_from, tab: "text"))
  end

  it "ignores a lesson once it is completed and a started row of a lesson that is gone" do
    open(where_from)
    finish("where-from")
    expect(progress.resume).to(have_attributes(current: false, lesson: hello))

    CourseCompletion.create!(user:, slug: "gone", total: 3)
    expect(progress.resume.lesson).to(eq(hello))
  end

  it "opens a lesson saved on a tab that is gone on its first tab" do
    open(hello)
    CourseCompletion.find_by(user:, slug: "hello").update!(tab: "characters")

    expect(progress.resume).to(have_attributes(lesson: hello, current: true, tab: nil))
  end

  it "never counts a started lesson as passed" do
    open(hello, answers: hello.task_keys.excluding(hello.counted_keys.last).index_with(true))
    progress = described_class.new(user)

    expect(progress.completions).to(be_empty)
    expect(progress.started.keys).to(eq(["hello"]))
    expect(progress.slice_for("novice1").done).to(eq(0))
    expect(progress.overall).to(eq(0))
    expect(progress.pace).to(be_nil)
    expect(Learn::NextStep.new(user).send(:lesson_done_today?)).to(be(false))
  end

  it "is what the next step and the home page offer" do
    open(where_from)

    expect(Learn::Home.new(user).resume_lesson).to(eq(where_from))
    expect(Learn::NextStep.new(user).send(:next_lesson)).to(eq(where_from))
  end
end
