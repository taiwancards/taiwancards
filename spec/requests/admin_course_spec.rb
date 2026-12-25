# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin course" do
  let(:learner) { create(:user, email: "learner@example.com") }
  let(:lesson) { Huayu::CourseLessons.lessons.first }
  let(:other) { Huayu::CourseLessons.lessons.second }

  def answer(user, lesson, wrong: [], keys: lesson.task_keys)
    CourseCompletion.progress(
      user:,
      lesson:,
      tab: "exercises",
      answers: keys.index_with { |key| wrong.exclude?(key).to_s }
    )
  end

  def rows(id) = Nokogiri::HTML(response.body).css("##{id} td.tabular-nums").map(&:text)

  it "sends a visitor and a non-admin away" do
    get(admin_course_path)
    expect(response).to(redirect_to(root_path))

    sign_in(learner)
    get(admin_course_path)
    expect(response).to(redirect_to(root_path))
  end

  it "opens with no activity at all" do
    sign_in(create(:user, :admin))

    get(admin_course_path)

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(I18n.t("admin.course.title"), I18n.t("admin.activity_empty")))
  end

  it "shows ratings without a text, reports, scores, guest views and the most missed exercises" do
    missed = lesson.counted_tasks.first
    answer(learner, lesson, wrong: [missed.key])
    answer(create(:user), other, keys: other.task_keys.first(1))
    answer(admin = create(:user, :admin), lesson)
    CourseFeedback.keep(user: learner, slug: lesson.slug, rating: "clear")
    CourseFeedback.keep(
      user: create(:user),
      slug: lesson.slug,
      rating: "unclear",
      report: "The second line has a typo."
    )
    PageView.create!(day: Date.current, path: "/course/#{lesson.slug}", views: 7)
    sign_in(admin)

    get(admin_course_path)

    keys = lesson.task_keys.uniq.size
    expect(rows("lesson-#{lesson.slug}")).to(
      eq(["1", "1", "#{((keys - 1) * 100.0 / keys).round}%", "7", "1", "0", "1"])
    )
    expect(rows("lesson-#{other.slug}").first(2)).to(eq(%w[1 0]))
    expect(response.body).to(include("The second line has a typo.", I18n.t("course.feedback.clear"), "1/1 · 100%"))
    expect(response.body).to(include(admin_course_path(user: learner.id)))
  end

  it "shows one learner's lessons with every answer, and the pages they moved between" do
    missed = lesson.counted_tasks.first
    answer(learner, lesson, wrong: [missed.key])
    answer(create(:user), other)
    ActivityEvent.record(
      user: learner,
      controller: "course",
      action: "show",
      verb: "GET",
      path: "/course/#{lesson.slug}"
    )
    ActivityEvent.record(user: learner, controller: "dict", action: "index", verb: "GET", path: "/dict")
    sign_in(create(:user, :admin))

    get(admin_course_path(user: learner.id))

    page = Nokogiri::HTML(response.body)
    marks = page.css("details li span:first-child").map(&:text)
    expect(marks.tally).to(eq("✓" => lesson.task_keys.uniq.size - 1, "✗" => 1))
    expect(page.at_css("main")&.text || page.text).to(include(lesson.heading(:en)))
    expect(page.css("a[href$='/course/#{other.slug}']")).to(be_empty)
    expect(page.css("a[href$='/course/#{lesson.slug}']").size).to(eq(2))
    expect(page.css("a[title*='/dict']")).to(be_empty)
  end

  it "shows a finished exam" do
    stage = Huayu::CourseLessons.stages.find { |entry| entry.exam.any? }
    CourseCompletion.record(user: learner, slug: stage.exam_slug, score: 3, total: 4)
    sign_in(create(:user, :admin))

    get(admin_course_path(user: learner.id))

    expect(response.body).to(include(I18n.t("admin.course.exam"), "✓ 3/4 · 75%"))
  end
end
