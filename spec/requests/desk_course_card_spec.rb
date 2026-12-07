# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Course on the home screen" do
  before { use_course_fixture }

  def page = Nokogiri::HTML(response.body)

  def course_card
    page.css("section").find { |section| section.at_css("a[href='/en/course/#{@expected_slug}']") && !hero?(section) }
  end

  def hero?(section) = section["class"].to_s.include?("bg-brand-soft")

  def finish(user, *slugs)
    slugs.each { |slug| CourseCompletion.record(user:, slug:, score: 2, total: 2) }
  end

  %w[tocfl classes].each do |goal|
    context("for the goal #{goal}") do
      it "offers lesson 1 to a learner who has not started, without a progress bar" do
        sign_in(create(:user, prefs: {"goal" => goal, "start_level" => "zhuyin"}))
        @expected_slug = "hello"

        get("/desk")

        card = course_card
        expect(card).to(be_present)
        expect(card.text).to(include("Course · First weeks", "Lesson 1. Hello, Xiaohua"))
        expect(card.css("a").map { |link| [link.text, link["href"]] }).to(eq([["Open the lesson", "/en/course/hello"]]))
        expect(card.at_css(".bg-primary[style]")).to(be_nil)
        expect(card.text).not_to(include("First evening"))
      end

      it "continues with the next lesson and shows the stage progress" do
        user = sign_in(create(:user, prefs: {"goal" => goal, "start_level" => "zhuyin"}))
        finish(user, "hello")
        @expected_slug = "where-from"

        get("/desk")

        card = course_card
        expect(card.text).to(include("Lesson 2. Where from", "This stage: 1 of 2 lessons"))
        expect(card.at_css(".bg-primary[style]")["style"]).to(eq("width: 50%"))
      end

      it "leaves the card out once the course is behind the learner" do
        user = sign_in(create(:user, prefs: {"goal" => goal, "start_level" => "zhuyin"}))
        finish(user, "hello", "where-from", "scooters")
        @expected_slug = "hello"

        get("/desk")

        expect(response).to(have_http_status(:ok))
        expect(response.body).not_to(include(I18n.t("desk.guided.lesson_open")))
      end
    end
  end

  it "puts the card below the layout's own main block" do
    sign_in(create(:user, prefs: {"goal" => "tocfl", "start_level" => "zhuyin"}))

    get("/desk")

    body = response.body
    expect(body.index("desk-start")).to(be < body.index("/en/course/hello"))
    expect(body.index(I18n.t("desk.exam.no_plan_title"))).to(be < body.index("/en/course/hello"))
  end

  it "keeps the guided hero as it was and adds no second card" do
    learner = sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "experienced", "level" => "1"}))
    finish(learner, "hello")

    get("/desk")

    hero = page.css("section").find { |section| hero?(section) }
    expect(hero.css("p").map { |node| node.text.squish }).to(
      eq(["Course · First weeks", "Lesson 2. Where from", "A neighbour asks.", "This stage: 1 of 2 lessons"])
    )
    expect(hero.at_css("p.text-lg.font-bold.leading-snug")).to(be_present)
    expect(hero.at_css("p.text-brand")).to(be_present)
    expect(hero.at_css(".h-2.bg-background .bg-primary")["style"]).to(eq("width: 50%"))
    expect(hero.css("a").map { |link| link["href"] }).to(eq(%w[/en/course/where-from /en/course]))
    expect(page.css("a[href='/en/course/where-from']").size).to(eq(1))
  end
end
