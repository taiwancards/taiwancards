# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Stats and settings" do
  it "renders the progress summary" do
    get("/progress")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(I18n.t("stats.known_words")))
  end

  it "clamps study settings to their permitted range" do
    patch(
      "/settings",
      params: {
        setting: {desired_retention: "0.5", daily_new_limit: "9999", session_size: "0", learn_ahead_minutes: "15"}
      }
    )

    preferences = Study::Preferences.for(current_user.reload)
    expect(preferences.desired_retention).to(eq(0.7))
    expect(preferences.daily_new_limit).to(eq(500))
    expect(preferences.session_size).to(eq(1))
    expect(preferences.learn_ahead_minutes).to(eq(15))
  end

  it "turns a study pace into the share of cards to keep" do
    {"calm" => 0.87, "exam" => 0.95, "steady" => 0.9}.each do |pace, share|
      current = Study::Preferences.for(current_user.reload).desired_retention
      patch("/settings", params: {setting: {pace:, desired_retention: current.to_s}})

      expect(Study::Preferences.for(current_user.reload)).to(have_attributes(desired_retention: share, pace:))
    end
  end

  it "takes an exact share when the learner types one" do
    patch("/settings", params: {setting: {pace: "steady", desired_retention: "0.92"}})

    expect(Study::Preferences.for(current_user.reload)).to(have_attributes(desired_retention: 0.92, pace: "exact"))
    get("/settings/edit")
    expect(response.parsed_body.at_css("input[type=radio][checked]")["value"]).to(eq("exact"))
  end

  it "adds tone and writing to the daily session and takes them out again" do
    extras = -> { Study::Preferences.for(User.find(current_user.id)).extra_facets }

    patch("/settings", params: {setting: {extra_facets: ["", "writing", "tone", "listening"]}})
    expect(extras.call).to(eq(%w[tone writing]))

    get("/settings/edit")
    expect(response.parsed_body.css("input[name='setting[extra_facets][]'][checked]").pluck("value")).to(
      eq(%w[tone writing])
    )

    patch("/settings", params: {setting: {daily_new_limit: "12"}})
    expect(extras.call).to(eq(%w[tone writing]))

    patch("/settings", params: {setting: {extra_facets: [""]}})
    expect(extras.call).to(be_empty)
  end

  it "keeps one person's study settings off everybody else's" do
    patch("/settings", params: {setting: {daily_new_limit: "77"}})

    expect(Study::Preferences.for(current_user.reload).daily_new_limit).to(eq(77))
    expect(Setting.instance.daily_new_limit).to(eq(Setting::DEFAULTS["daily_new_limit"]))
    expect(Study::Preferences.for(create(:user)).daily_new_limit).to(eq(Setting::DEFAULTS["daily_new_limit"]))
  end

  it "restores a person to the installation defaults" do
    patch("/settings", params: {setting: {daily_new_limit: "77"}})
    delete("/settings")

    expect(Study::Preferences.for(current_user.reload).daily_new_limit).to(eq(Setting::DEFAULTS["daily_new_limit"]))
  end

  it "serves the Hotwire Native path configuration" do
    get("/configurations/ios")
    rules = response.parsed_body["rules"]
    expect(rules.first["properties"]["context"]).to(eq("modal"))
    expect(rules.last["patterns"]).to(eq([".*"]))
  end

  it "lets an administrator promote their settings to the installation defaults" do
    sign_in(create(:user, :admin))

    patch("/settings", params: {setting: {daily_new_limit: "33"}, as_default: "1"})

    expect(Setting.instance.daily_new_limit).to(eq(33))
    expect(Study::Preferences.for(create(:user)).daily_new_limit).to(eq(33))
  end

  it "ignores the installation-default flag from everybody else" do
    patch("/settings", params: {setting: {daily_new_limit: "33"}, as_default: "1"})

    expect(Study::Preferences.for(current_user.reload).daily_new_limit).to(eq(33))
    expect(Setting.instance.daily_new_limit).to(eq(Setting::DEFAULTS["daily_new_limit"]))
  end
end
