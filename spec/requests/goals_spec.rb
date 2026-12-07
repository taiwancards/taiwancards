# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Study goals" do
  it "stores the choice and returns to the page it was made on" do
    user = sign_in(create(:user, :undecided))

    patch("/goal", params: {goal: "classes"}, headers: {"Referer" => "http://www.example.com/en/dict"})

    expect(user.reload.goal).to(eq("classes"))
    expect(response).to(redirect_to("/en/dict"))
  end

  it "ignores a mode it does not know" do
    user = sign_in(create(:user, :undecided))

    patch("/goal", params: {goal: "everything"})

    expect(user.reload.goal).to(be_nil)
  end

  it "survives a progress reset" do
    user = sign_in(create(:user, prefs: {"goal" => "tocfl"}))

    delete("/profile/reset")

    expect(user.reload.goal).to(eq("tocfl"))
  end

  it "can be changed from the profile" do
    get("/profile")

    expect(response.body).to(include("id=\"goal\""))
    User::GOALS.each { |goal| expect(response.body).to(include("value=\"#{goal}\"")) }
  end

  it "opens the study menu with the day's screen for an exam candidate and keeps the exam tools in the TOCFL group" do
    sign_in(create(:user, prefs: {"goal" => "tocfl"}))

    get("/menu")

    expect(response.body.index("href=\"#{desk_path}\"")).to(be < response.body.index("href=\"#{course_path}\""))
    tocfl = Nokogiri::HTML(response.body).css("section").find { |section|
      section.at_css("h2")&.text == I18n.t("nav.group_tocfl")
    }
    expect(tocfl.css("a").pluck("href")).to(include(study_plan_path, exams_path))
  end

  it "puts the course first for a guided learner and the decks first for a class-goer" do
    sign_in(create(:user, prefs: {"goal" => "guided"}))
    get("/menu")
    guided = response.body

    sign_in(create(:user, prefs: {"goal" => "classes"}))
    get("/menu")
    classes = response.body

    course = "href=\"#{course_path}\""
    decks = "href=\"#{desks_path}\""
    expect(guided.index(course)).to(be < guided.index(decks))
    expect(classes.index(decks)).to(be < classes.index(course))
  end

  it "marks what the mode recommends without hiding anything" do
    sign_in(create(:user, prefs: {"goal" => "tocfl"}))

    get("/menu")

    expect(response.body.scan("for you").size).to(be >= 3)
    expect(response.body).to(include("href=\"#{characters_path}\""))
  end
end
