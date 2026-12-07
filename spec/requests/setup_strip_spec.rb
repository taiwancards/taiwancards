# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The setup strip" do
  def strip = Nokogiri::HTML5(response.body).at_css("#setup-strip")

  def visit(path, user)
    sign_in(user)
    get(path)
    expect(response).to(have_http_status(:ok), path)
  end

  it "tells an unconfigured account it is led as a beginner, on every ordinary page, with one link to the setup" do
    user = create(:user, :undecided)

    %w[/en/dict /en/menu /en/course].each do |path|
      visit(path, user)

      expect(strip).to(be_present, path)
      expect(strip.text).to(include(I18n.t("setup.strip.short"), I18n.t("setup.strip.full")))
      expect(strip.css("a").map { |link| [link.text.strip, link["href"]] }).to(
        eq([[I18n.t("setup.strip.link"), "/en/start"]])
      )
    end
  end

  it "speaks the language of the page" do
    visit("/ru/dict", create(:user, :undecided, locale: "ru"))

    expect(strip.text).to(include(I18n.t("setup.strip.short", locale: :ru)))
    expect(strip.at_css("a").text.strip).to(eq("Настроить"))
  end

  it "stays until both the goal and the starting point are known" do
    visit("/en/dict", create(:user, prefs: {"goal" => "tocfl", "language_chosen" => true}))
    expect(strip).to(be_present)

    visit("/en/dict", create(:user, prefs: {"start_level" => "zero", "language_chosen" => true}))
    expect(strip).to(be_present)

    visit("/en/dict", create(:user, prefs: {"goal" => "tocfl", "start_level" => "zero", "language_chosen" => true}))
    expect(strip).to(be_nil)
  end

  it "leaves the home page to its fuller card" do
    visit("/en/desk", create(:user, :undecided))

    expect(strip).to(be_nil)
    expect(response.body).to(include("id=\"setup-offer\""))
  end

  it "is not shown on the setup page itself" do
    visit("/en/start", create(:user, :undecided))

    expect(strip).to(be_nil)
  end

  it "keeps out of full-bleed pages and study sessions" do
    user = create(:user, :undecided)

    visit("/en", user)
    expect(strip).to(be_nil)

    visit("/en/study", user)
    expect(strip).to(be_nil)
  end

  it "waits while the language dialog is up" do
    visit("/en/dict", create(:user, :new_arrival))

    expect(response.body).to(include("id=\"language-dialog\""))
    expect(strip).to(be_nil)
  end

  it "is not shown to an admin looking through an unconfigured account" do
    learner = create(:user, :undecided)
    sign_in(create(:user, :admin, locale: "en"))
    post(admin_impersonate_path(learner))

    get("/en/dict")

    expect(response).to(have_http_status(:ok))
    expect(strip).to(be_nil)
  end

  it "stays out of a guest's way" do
    reset!

    get("/en/dict")

    expect(response).to(have_http_status(:ok))
    expect(strip).to(be_nil)
  end
end
