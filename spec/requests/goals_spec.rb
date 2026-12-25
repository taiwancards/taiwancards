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

  it "keeps the exam tools in one group and leaves the day's screen to the bottom tabs" do
    sign_in(create(:user, prefs: {"goal" => "tocfl"}))

    get("/menu")

    expect(Nokogiri::HTML(response.body).css("main a").pluck("href")).not_to(include(desk_path))
    exams = Nokogiri::HTML(response.body).at_css("#menu-exams")
    expect(exams.css("a").pluck("href")).to(include(study_plan_path, exams_path))
  end

  it "lists the study group in the same order whatever the goal" do
    orders = %w[guided classes].map do |goal|
      sign_in(create(:user, prefs: {"goal" => goal}))
      get("/menu")
      Nokogiri::HTML(response.body).css("#menu-study a").pluck("href")
    end

    expect(orders.uniq).to(eq([[desks_path, course_path, placement_path, triage_path]]))
  end

  it "marks what the mode recommends without hiding anything" do
    sign_in(create(:user, prefs: {"goal" => "tocfl"}))

    get("/menu")

    expect(response.body.scan("for you").size).to(be >= 3)
    expect(response.body).to(include("href=\"#{characters_path}\""))
  end
end
