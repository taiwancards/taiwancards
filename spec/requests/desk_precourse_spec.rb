# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Pre-course on the home screen" do
  before do
    use_course_fixture
    use_starter_fixture
  end

  def page = Nokogiri::HTML(response.body)

  def row = page.at_css("#precourse")

  def learner(goal, prefs = {})
    sign_in(create(:user, prefs: {"goal" => goal, "start_level" => "zero"}.merge(prefs)))
  end

  %w[guided tocfl classes].each do |goal|
    context("for the goal #{goal}") do
      it "keeps the course lesson as the primary block and puts the pre-course in a quiet row under it" do
        learner(goal)

        get("/desk")

        body = response.body
        expect(body.index("/en/course/hello")).to(be < body.index("id=\"precourse\""))
        expect(row["class"]).to(include("border-dashed"))
        expect(row["class"]).not_to(include("bg-brand-soft"))
        expect(row.text).to(include("First steps: sounds and zhuyin", "Lesson 1 · Hello", "Skip"))
        expect(page.css("section.bg-brand-soft a[href^='/en/starter/']")).to(be_empty)
        expect(page.at_css("#desk-start")["href"]).not_to(start_with("/en/starter/"))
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

  it "skips from the home screen and lands back on it" do
    user = learner("guided")

    post("/starter/skip", headers: {"HTTP_REFERER" => "/en/desk"})

    expect(response).to(redirect_to("/en/desk"))
    expect(Learn::Starter.new(user.reload)).to(be_skipped)
  end
end
