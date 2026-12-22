# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261222120000_count_answered_course_lessons")

RSpec.describe CountAnsweredCourseLessons do
  let(:lesson) { Huayu::CourseLessons.find("hello") }
  let(:visited) { Time.zone.local(2026, 12, 20, 9, 30) }

  def row(user: create(:user), slug: "hello", **fields)
    CourseCompletion.create!(user:, slug:, total: 6, tab: "characters", updated_at: visited, **fields)
  end

  def migrate = ActiveRecord::Migration.suppress_messages { described_class.new.migrate(:up) }

  it "counts a started row whose exercises are all answered, at the time of its last visit" do
    use_course_fixture(CourseTasksFixture::DATA)
    right, wrong = lesson.counted_keys.each_slice(2).to_a
    answers = right.index_with(true).merge(Array(wrong).index_with(false), lesson.checks.first.key => true)
    counted = row(answers: answers.merge("gone" => true))

    migrate

    expect(counted.reload).to(
      have_attributes(
        completed_at: visited,
        updated_at: visited,
        score: right.size + 1,
        total: answers.size,
        answers: {}
      )
    )
  end

  it "leaves an unfinished row, an opened row, a finished row and rows of other sections as they were" do
    use_course_fixture(CourseTasksFixture::DATA)
    untouched = [
      row(answers: lesson.counted_keys.drop(1).index_with(true), score: 2),
      row(answers: {}),
      row(answers: {}, score: 4, completed_at: visited),
      row(slug: "starter:hello", answers: {"x" => true}),
      row(slug: "gone", answers: {"x" => true})
    ]
    before = untouched.map(&:attributes)

    migrate

    expect(untouched.map { |entry| entry.reload.attributes }).to(eq(before))
  end

  it "works on the real lessons through the map of task keys" do
    Huayu::CourseLessons.reset!
    mapped = Huayu::CourseLessons::TASK_KEYS.value.values.to_set
    real = Huayu::CourseLessons.lessons.find { |entry| entry.counted_keys.any? { |key| mapped.include?(key) } }
    counted = row(slug: real.slug, answers: real.counted_keys.index_with(true))

    migrate

    expect(counted.reload).to(have_attributes(completed_at: visited, total: real.counted_keys.size))
  end

  it "stops the release when rows wait and the course data is not there" do
    use_course_fixture({})
    row(answers: {"x" => true})

    expect { migrate }.to(raise_error(ActiveRecord::MigrationError))
  end
end
