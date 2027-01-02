# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The first screen of a new account" do
  before { use_starter_fixture }

  def visit(prefs)
    user = sign_in(create(:user, prefs: {"language_chosen" => true, **prefs}))
    get("/en/desk")
    user
  end

  def steps = response.parsed_body.at_css("#first-steps")

  def main_buttons = steps.css("a.bg-primary")

  it "shows one thing to do, the setup, and a quiet way around it" do
    visit({})

    expect(steps["data-step"]).to(eq("setup"))
    expect(steps.css("li").size).to(eq(3))
    expect(steps.css("li[aria-current=step]").size).to(eq(1))
    expect(main_buttons.pluck("href")).to(eq(["/en/start"]))
    expect(steps.at_css("li[aria-current=step]").text).to(include(I18n.t("first_steps.setup.skip")))
    expect(response.body).not_to(include("id=\"setup-offer\"", I18n.t("desk.due")))
  end

  it "ticks the setup off and points at the first lesson" do
    visit({"goal" => "guided", "start_level" => "zero"})

    expect(steps["data-step"]).to(eq("begin"))
    expect(steps.css("li").first.text).to(include("✓", I18n.t("first_steps.done")))
    expect(main_buttons.pluck("href")).to(contain_exactly(a_string_starting_with("/en/starter/")))
    expect(steps.text).to(include(I18n.t("next_step.starter.title")))
  end

  it "sends someone with words of their own to make a deck" do
    visit({"goal" => "classes"})

    expect(main_buttons.pluck("href")).to(eq(["/en/desks/new"]))
  end

  it "gives way to the usual day screen after the first card, deck or exam plan" do
    started = [
      -> (user) do
        lexeme = create(:lexeme)
        LexemeMemory.create!(user:, lexeme:, facet: :recognition, state: :review, activated_at: 1.day.ago)
      end,
      -> (user) { Collection.create!(kind: :manual, name: "Lesson 1", user:) },
      -> (user) { StudyPlan.create!(user:, target_level: "Novice1", target_date: 30.days.from_now.to_date) }
    ]

    started.each do |start|
      user = visit({"goal" => "guided", "start_level" => "zero"})
      expect(steps).to(be_present)

      start.call(user)
      get("/en/desk")
      expect(steps).to(be_nil)
      expect(response.parsed_body.at_css("#desk-start")).to(be_present)
    end
  end

  it "has every line in all six languages" do
    Locales::ALL.each do |locale|
      user = sign_in(create(:user, locale:, prefs: {"language_chosen" => true}))
      get("/#{user.locale}/desk")

      expect(response.body).not_to(include("translation missing"), locale)
      expect(steps.text).to(include(I18n.t("first_steps.title", locale:)), locale)
    end
  end
end
