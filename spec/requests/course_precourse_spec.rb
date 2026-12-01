# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Course index: stage tabs and the pre-course" do
  before do
    Huayu::CourseProgress.forget_words!
    use_course_fixture
    use_starter_fixture
  end

  after { Huayu::CourseProgress.forget_words! }

  def page = Nokogiri::HTML(response.body)

  def tabs = page.css("[role='tablist'] [role='tab']")

  def panel(slug) = page.at_css("[role='tabpanel']#stage-#{slug}")

  def block = page.at_css("#precourse")

  def learner(prefs = {})
    sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "zero"}.merge(prefs)))
  end

  def finish(user, *slugs) = slugs.each { |slug| CourseCompletion.record(user:, slug:, score: 2, total: 2) }

  describe "the stage tabs" do
    it "puts one tab per stage above the panels, each a plain anchor to its panel with its lesson count" do
      get("/course")

      expect(tabs.map { |tab| tab["href"] }).to(eq(%w[#stage-novice1 #stage-novice2]))
      expect(tabs.map { |tab| tab["data-tab-name"] }).to(eq(%w[novice1 novice2]))
      expect(tabs.map { |tab| tab.css("span").map(&:text).first(3) }).to(
        eq(
          [
            ["Novice 1", "First weeks", I18n.t("course.stage_lessons", count: 2)],
            ["Novice 2", "Settling in", I18n.t("course.stage_lessons", count: 1)]
          ]
        )
      )
      expect(page.css("[role='tabpanel']").map { |node| node["id"] }).to(eq(%w[stage-novice1 stage-novice2]))
      expect(page.css("[role='tabpanel'].hidden")).to(be_empty)
      expect(response.body.index("role=\"tablist\"")).to(be < response.body.index("role=\"tabpanel\""))
    end

    it "keeps each stage's lessons and exam inside its own panel" do
      get("/course")

      expect(panel("novice1").css("a[href^='/en/course/']").map { |link| link["href"] }).to(
        include("/en/course/hello", "/en/course/where-from")
      )
      expect(panel("novice1").to_html).not_to(include("/en/course/scooters"))
      expect(panel("novice2").to_html).to(include("/en/course/scooters"))
    end

    it "opens a guest on Novice 1 and syncs the choice with the address fragment", :no_auth do
      get("/course")

      root = page.at_css("[data-controller='tabs']")
      expect(root["data-tabs-active-value"]).to(eq("novice1"))
      expect(root["data-tabs-fragment-value"]).to(eq("true"))
    end

    it "opens a learner mid-course on the stage of the lesson they would continue" do
      user = learner
      finish(user, "hello", "where-from")

      get("/course")

      expect(page.at_css("[data-controller='tabs']")["data-tabs-active-value"]).to(eq("novice2"))
      expect(tabs.first.css("span[title]").map { |bar| bar["title"] }).to(eq(["2/2"]))
    end

    it "sends a lesson's back link to its own stage" do
      get("/course/scooters")

      expect(page.css("a[href='/en/course#novice2']")).not_to(be_empty)
    end

    it "counts the lessons of the real course from its data, four stages in order" do
      Huayu::CourseLessons.reset!
      allow(Huayu::CourseLessons::DATA).to(receive(:value).and_call_original)

      get("/course")

      counts = Huayu::CourseLessons.stages.to_h { |stage|
        [stage.slug, Huayu::CourseLessons.by_stage[stage.slug].size]
      }
      expect(tabs.map { |tab| tab["data-tab-name"] }).to(eq(%w[novice1 novice2 a1 a2]))
      tabs.each do |tab|
        expect(tab.text).to(include(I18n.t("course.stage_lessons", count: counts.fetch(tab["data-tab-name"]))))
      end
    end
  end

  describe "the pre-course block" do
    it "sits at the top of the Novice 1 panel, before its lessons, and nowhere else" do
      learner
      get("/course")

      html = panel("novice1").to_html
      expect(html.index("id=\"precourse\"")).to(be < html.index("/en/course/hello"))
      expect(page.css("#precourse").size).to(eq(1))
      expect(panel("novice2").at_css("#precourse")).to(be_nil)
    end

    it "is quieter than the lessons: dashed, unfilled, small" do
      learner
      get("/course")

      classes = block["class"]
      expect(classes).to(include("border-dashed"))
      expect(classes).not_to(include("bg-card"))
      expect(block.at_css(".text-base, .text-lg")).to(be_nil)
    end

    it "tells a guest it needs a sign-in that returns to the first lesson, with nothing personal on the page", :no_auth do
      get("/course")

      expect(block["data-precourse"]).to(eq("guest"))
      expect(block.text).to(
        include("First steps: sounds and zhuyin", "3 short lessons", "Sign in to use these: they save your words")
      )
      expect(block.at_css("a")["href"]).to(eq("/en/starter/hello"))
      expect(block.at_css("form")).to(be_nil)
      expect(response.body).not_to(include("authenticity_token"))
    end

    it "offers the first lesson and a skip to a learner who has not begun" do
      learner
      get("/course")

      expect(block["data-precourse"]).to(eq("offered"))
      expect(block.text).to(include("3 short lessons", "Lesson 1 · Hello", "Skip"))
      expect(block.text).not_to(include("Lessons 0/3"))
      expect(block.at_css("a[href='/en/starter/hello']")).to(be_present)
      expect(block.at_css("form[action='/en/starter/skip'] button")).to(be_present)
    end

    it "shows k of n and the next lesson to a learner on the way, ignoring stale rows" do
      user = learner
      finish_starter(user, "hello", "gone")
      get("/course")

      expect(block["data-precourse"]).to(eq("in_progress"))
      expect(block.text).to(include("Lessons 1/3", "Lesson 2 · Goodbye"))
      expect(block.at_css("a[href='/en/starter/goodbye']")).to(be_present)
    end

    it "marks the track done without a skip" do
      user = learner
      finish_starter(user)
      get("/course")

      expect(block["data-precourse"]).to(eq("done"))
      expect(block.text).to(include("Lessons 3/3", "✓"))
      expect(block.at_css("form")).to(be_nil)
    end

    it "lets a learner who skipped bring it back from here" do
      user = learner
      Learn::Starter.new(user).skip!
      get("/course")

      expect(block["data-precourse"]).to(eq("skipped"))
      form = block.at_css("form[action='/en/starter/skip']")
      expect(form.at_css("input[name='_method']")["value"]).to(eq("delete"))
      expect(form.text).to(include("Show again"))
    end

    it "is absent for a learner who reads zhuyin" do
      learner("start_level" => "zhuyin")
      get("/course")

      expect(block).to(be_nil)
    end

    it "never adds the pre-course to the course's numbers" do
      user = learner
      finish_starter(user)
      get("/course")

      expect(tabs.first.text).to(include("2 lessons"))
      expect(panel("novice1").text).to(include("Lessons 0/2"))
      expect(Huayu::CourseProgress.new(user).overall).to(eq(0))
    end
  end

  describe "the hint on course lesson 1" do
    def hint = page.at_css("#starter-hint")

    it "is static for a guest and points to the pre-course on the index", :no_auth do
      get("/course/hello")

      expect(hint.text.squish).to(eq("Can't read zhuyin yet? Start with the sounds"))
      expect(hint.at_css("a")["href"]).to(eq("/en/course#novice1"))
    end

    it "sits at the top of the lesson, before its title" do
      get("/course/hello")

      expect(response.body.index("starter-hint")).to(be < response.body.index("<h1"))
    end

    it "takes a learner who has begun straight to their next lesson" do
      user = learner
      finish_starter(user, "hello")
      get("/course/hello")

      expect(hint.at_css("a")["href"]).to(eq("/en/starter/goodbye"))
    end

    it "is gone for a learner who finished, skipped or reads zhuyin" do
      done = learner
      finish_starter(done)
      get("/course/hello")
      expect(hint).to(be_nil)

      skipped = learner
      Learn::Starter.new(skipped).skip!
      get("/course/hello")
      expect(hint).to(be_nil)

      learner("start_level" => "zhuyin")
      get("/course/hello")
      expect(hint).to(be_nil)
    end

    it "is only on lesson 1", :no_auth do
      get("/course/where-from")

      expect(hint).to(be_nil)
    end
  end
end
