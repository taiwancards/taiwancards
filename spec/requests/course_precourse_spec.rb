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

  def stage_tabs = tabs.reject { |tab| tab["data-tab-name"] == "starter" }

  def panel(slug) = page.at_css("[role='tabpanel']#stage-#{slug}")

  def starter_tab = page.at_css("[role='tablist'] #tab-starter")

  def starter_panel = panel("starter")

  def active_tab = page.at_css("[data-controller='tabs']")["data-tabs-active-value"]

  def learner(prefs = {})
    sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "zero"}.merge(prefs)))
  end

  def finish(user, *slugs) = slugs.each { |slug| CourseCompletion.record(user:, slug:, score: 2, total: 2) }

  describe "the stage tabs" do
    it "puts the pre-course first and then one tab per stage, each a plain anchor to its panel with its lesson count" do
      get("/course")

      expect(tabs.map { |tab| tab["href"] }).to(eq(%w[#stage-starter #stage-novice1 #stage-novice2]))
      expect(tabs.map { |tab| tab["data-tab-name"] }).to(eq(%w[starter novice1 novice2]))
      expect(tabs.map { |tab| tab.css("span").map(&:text).first(3) }).to(
        eq(
          [
            ["Start", "Sounds and zhuyin", I18n.t("course.stage_lessons", count: 3)],
            ["Novice 1", "First weeks", I18n.t("course.stage_lessons", count: 2)],
            ["Novice 2", "Settling in", I18n.t("course.stage_lessons", count: 1)]
          ]
        )
      )
      expect(page.css("[role='tabpanel']").map { |node| node["id"] }).to(
        eq(%w[stage-starter stage-novice1 stage-novice2])
      )
      expect(page.css("[role='tabpanel'].hidden")).to(be_empty)
      expect(response.body.index("role=\"tablist\"")).to(be < response.body.index("role=\"tabpanel\""))
    end

    it "keeps each stage's lessons and exam inside its own panel" do
      shelf = opened("/course")
      first, second = %w[novice1 novice2].map { |slug| shelf.at_css("[role='tabpanel']#stage-#{slug}") }

      expect(first.css("a[href^='/en/course/']").map { |link| link["href"] }).to(
        include("/en/course/hello", "/en/course/where-from")
      )
      expect(first.to_html).not_to(include("/en/course/scooters"))
      expect(second.to_html).to(include("/en/course/scooters"))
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

      expect(active_tab).to(eq("novice2"))
      expect(stage_tabs.first.css("span[title]").map { |bar| bar["title"] }).to(eq(["2/2"]))
    end

    it "sends a lesson's back link to its own stage" do
      get("/course/scooters")

      expect(page.css("a[href='/en/course#novice2']")).not_to(be_empty)
    end

    it "counts the lessons of the real course from its data, five stages in order" do
      Huayu::CourseLessons.reset!
      allow(Huayu::CourseLessons::DATA).to(receive(:value).and_call_original)

      get("/course")

      counts = Huayu::CourseLessons.stages.to_h { |stage|
        [stage.slug, Huayu::CourseLessons.by_stage[stage.slug].size]
      }
      expect(tabs.map { |tab| tab["data-tab-name"] }).to(eq(%w[starter novice1 novice2 a1 a2 b1]))
      stage_tabs.each do |tab|
        expect(tab.text).to(include(I18n.t("course.stage_lessons", count: counts.fetch(tab["data-tab-name"]))))
      end
    end
  end

  describe "the pre-course tab" do
    it "takes a full row of its own on a phone and a fair share of one row from sm up" do
      get("/course")

      classes = starter_tab["class"].split
      expect(classes).to(include("basis-full", "flex-row", "min-h-11", "sm:basis-0", "sm:flex-1", "sm:flex-col"))
      expect(page.at_css("[role='tablist']")["class"].split).to(include("flex-wrap", "sm:flex-nowrap"))
      expect(starter_tab["aria-controls"]).to(eq("stage-starter"))
      expect(starter_tab["data-action"]).to(eq("tabs#select keydown->tabs#move"))
    end

    it "is there for a guest with the lessons, the sign-in note and nothing personal", :no_auth do
      get("/course")

      expect(starter_tab).to(be_present)
      expect(starter_tab.at_css("span[title]")).to(be_nil)
      expect(starter_panel.at_css("h2").text).to(eq("First steps"))
      expect(starter_panel.text).to(
        include(
          "before Novice 1",
          "New to zhuyin, Taiwan's signs for sounds? Start here",
          "Sign in to use these: they save your words"
        )
      )
      expect(starter_panel.css("a").map { |link| link["href"] }).to(
        eq(%w[/en/starter/hello /en/starter/goodbye /en/starter/again])
      )
      expect(starter_panel.text).not_to(include("✓"))
      expect(starter_panel.at_css("form")).to(be_nil)
      expect(response.body).not_to(include("authenticity_token"))
    end

    it "shows each lesson's number, title, phrase and its translation" do
      learner
      get("/course")

      first = starter_panel.at_css("a[href='/en/starter/hello']")
      expect(first.text).to(include("Lesson 1", "Hello", "Hello!"))
      expect(first.at_css("[lang='zh-TW']").text).to(eq("你好！"))
      second = starter_panel.at_css("a[href='/en/starter/goodbye']")
      expect(second.text).to(include("Lesson 2", "Goodbye"))
      expect(second.at_css("[lang='zh-TW']")).to(be_nil)
    end

    it "is there for a learner who reads zhuyin, with no skip or restore anywhere in it" do
      learner("start_level" => "zhuyin")
      get("/course")

      expect(starter_tab).to(be_present)
      expect(starter_panel.css("a[href^='/en/starter/']").size).to(eq(3))
      expect(starter_panel.at_css("form")).to(be_nil)
      expect(page.at_css("#precourse")).to(be_nil)
    end

    it "shows k of n and ticks the lessons done for a learner on the way, ignoring stale rows" do
      user = learner
      finish_starter(user, "hello", "gone")
      get("/course")

      expect(starter_tab.at_css("span[title]")["title"]).to(eq("1/3"))
      expect(starter_panel.text).to(include("1/3", "Lessons 1/3"))
      expect(starter_panel.css(".text-emerald-600").size).to(eq(1))
      expect(starter_panel.at_css("a[href='/en/starter/hello']").text).to(include("✓"))
      expect(starter_panel.at_css("a[href='/en/starter/goodbye']").text).not_to(include("✓"))
    end

    it "ticks every lesson for a learner who finished the track" do
      user = learner
      finish_starter(user)
      get("/course")

      expect(starter_tab.at_css("span[title]")["title"]).to(eq("3/3"))
      expect(starter_panel.text).to(include("Lessons 3/3"))
      expect(starter_panel.css(".text-emerald-600").size).to(eq(3))
      expect(starter_panel.at_css("form")).to(be_nil)
    end

    it "is still there after a skip, with no way to restore from here" do
      user = learner
      Learn::Starter.new(user).skip!
      get("/course")

      expect(starter_tab).to(be_present)
      expect(starter_panel.at_css("form")).to(be_nil)
      expect(active_tab).to(eq("novice1"))
    end

    it "is absent when no track is loaded" do
      use_starter_fixture({})
      get("/course")

      expect(starter_tab).to(be_nil)
      expect(starter_panel).to(be_nil)
      expect(tabs.map { |tab| tab["data-tab-name"] }).to(eq(%w[novice1 novice2]))
    end

    it "never adds the pre-course to the course's numbers" do
      user = learner
      finish_starter(user)
      get("/course")

      expect(stage_tabs.first.text).to(include("2 lessons"))
      expect(panel("novice1").text).to(include("Lessons 0/2"))
      expect(Huayu::CourseProgress.new(user).overall).to(eq(0))
    end
  end

  describe "the tab a learner opens on" do
    it "is the pre-course for a beginner who has done nothing yet" do
      learner
      get("/course")

      expect(active_tab).to(eq("starter"))
    end

    it "is still the pre-course for a beginner on the way through it" do
      user = learner
      finish_starter(user, "hello")
      get("/course")

      expect(active_tab).to(eq("starter"))
    end

    it "is the stage once a beginner has finished one course lesson" do
      user = learner
      finish(user, "hello")
      get("/course")

      expect(active_tab).to(eq("novice1"))
    end

    it "is the stage for a learner who finished the pre-course" do
      user = learner
      finish_starter(user)
      get("/course")

      expect(active_tab).to(eq("novice1"))
    end

    it "is the stage for a learner who reads zhuyin" do
      learner("start_level" => "zhuyin")
      get("/course")

      expect(active_tab).to(eq("novice1"))
    end
  end

  describe "the hint on course lesson 1" do
    def hint = page.at_css("#starter-hint")

    it "is static for a guest and points to the pre-course tab on the index", :no_auth do
      get("/course/hello")

      expect(hint.text.squish).to(eq("Can't read zhuyin yet? Start with the sounds"))
      expect(hint["href"]).to(eq("/en/course#starter"))
    end

    it "sits at the top of the lesson, before its title" do
      get("/course/hello")

      expect(response.body.index("starter-hint")).to(be < response.body.index("<h1"))
    end

    it "takes a learner who has begun straight to their next lesson" do
      user = learner
      finish_starter(user, "hello")
      get("/course/hello")

      expect(hint["href"]).to(eq("/en/starter/goodbye"))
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
