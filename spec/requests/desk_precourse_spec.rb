# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Pre-course on the home screen", :past_first_steps do
  before do
    use_course_fixture
    use_starter_fixture
  end

  def page = response.parsed_body

  def row = page.at_css("#precourse")

  def learner(goal, prefs = {})
    sign_in(create(:user, prefs: {"goal" => goal, "start_level" => "zero"}.merge(prefs)))
  end

  %w[guided tocfl classes].each do |goal|
    context("for the goal #{goal}") do
      it "shows the pre-course instead of the course lesson while it is underway" do
        learner(goal)

        get("/desk")

        expect(row.text).to(include("First steps: sounds and zhuyin", "Lesson 1 · Hello", "Skip"))
        expect(row.at_css("a[href='/en/starter/hello']")).to(be_present)
        expect(page.css("a[href^='/en/course/']")).to(be_empty)
        expect(response.body).not_to(include(I18n.t("desk.guided.lesson_label", stage: "First weeks")))
        expect(page.at_css("#desk-start")["href"]).not_to(start_with("/en/starter/"))
      end

      it "brings the course lesson back once the pre-course is done" do
        finish_starter(learner(goal))

        get("/desk")

        expect(row).to(be_nil)
        expect(page.css("a[href='/en/course/hello']")).to(be_present)
      end

      it "leads on to the next course lesson once a course lesson is done, as the course page does" do
        user = learner(goal)
        CourseCompletion.record(user:, slug: "hello", score: 1, total: 1)

        get("/desk")

        expect(row).to(be_nil)
        expect(page.css("a[href='/en/course/where-from']")).to(be_present)
      end

      it "keeps the pre-course after a course lesson was only opened" do
        user = learner(goal)
        lesson = Huayu::CourseLessons.find("hello")
        CourseCompletion.progress(user:, lesson:, tab: "words", answers: {})

        get("/desk")
        expect(row.text).to(include("Lesson 1 · Hello"))

        get("/course")
        expect(page.at_css("[data-controller='tabs']")["data-tabs-active-value"]).to(eq("starter"))
      end

      it "shows how far the learner is" do
        user = learner(goal)
        finish_starter(user, "hello")

        get("/desk")

        expect(row.text).to(include("Lessons 1/3", "Lesson 2 · Goodbye"))
      end

      it "leaves the row out once it is skipped, done or the learner reads zhuyin" do
        skipped = learner(goal)
        Learn::Starter.new(skipped).skip!
        get("/desk")
        expect(row).to(be_nil)

        done = learner(goal)
        finish_starter(done)
        get("/desk")
        expect(row).to(be_nil)

        learner(goal, "start_level" => "zhuyin")
        get("/desk")
        expect(row).to(be_nil)
      end
    end
  end

  it "makes the pre-course the guided hero, the only block that says what comes next" do
    learner("guided")

    get("/desk")

    hero = page.at_css("section.bg-brand-soft")
    expect(hero.at_css("#precourse")).to(be_present)
    expect(hero.css("a").pluck("href")).to(eq(%w[/en/starter/hello]))
    expect(page.css("section.bg-brand-soft").size).to(eq(1))
    expect(page.at_css("#desk-start")["class"]).not_to(include("bg-primary"))
  end

  it "keeps the pre-course a quiet row in the exam and class layouts" do
    %w[tocfl classes].each do |goal|
      learner(goal)

      get("/desk")

      expect(row["class"]).to(include("border-dashed"))
    end
  end

  it "skips from the home screen and lands back on it" do
    user = learner("guided")

    post("/starter/skip", headers: {"HTTP_REFERER" => "/en/desk"})

    expect(response).to(redirect_to("/en/desk"))
    expect(Learn::Starter.new(user.reload)).to(be_skipped)
  end
end
