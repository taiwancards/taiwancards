# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Choosing a language on first entry" do
  let(:newcomer) { create(:user, :new_arrival, locale: "vi") }

  def dialog = Nokogiri::HTML5(response.body).at_css("#language-dialog")

  def welcomes = ReminderDelivery.where(user: newcomer, trigger: Reminders::Schedule::WELCOME)

  context("with a new account") do
    before { sign_in(newcomer) }

    it "puts one small dialog over the page, in the guessed language, with the guessed language first" do
      get("/vi/dict")

      expect(dialog).to(be_present)
      expect(dialog.attributes).to(include("role", "aria-modal", "data-controller"))
      expect(dialog["aria-labelledby"]).to(eq("language-dialog-title"))
      expect(dialog.at_css("#language-dialog-title").text).to(eq(I18n.t("language_step.heading", locale: :vi)))
      expect(dialog.text).to(include(I18n.t("language_step.lede", locale: :vi)))

      buttons = dialog.css("form[action^='/locale/'] button")
      expect(buttons.map { |button| button.text.strip }).to(
        eq(["Tiếng Việt", "English", "Bahasa Indonesia", "日本語", "Deutsch", "Русский"])
      )
      expect(buttons.map { |button| button["lang"] }).to(eq(%w[vi en id ja de ru]))
      expect(buttons.first["class"]).to(include("border-primary"))
      expect(buttons.drop(1).map { |button| button["class"] }).to(all(include("border-border")))
      expect(response.body).not_to(include("name=\"goal\""))
    end

    it "asks on the start page and on the home page too" do
      %w[/vi/start /vi/desk].each do |path|
        get(path)

        expect(dialog).to(be_present, path)
      end
    end

    it "takes one tap, stays on the same page in the chosen language and welcomes the account once" do
      post("/locale/de", headers: {"HTTP_REFERER" => "http://www.example.com/vi/dict?q=xuexiao"})

      expect(response).to(redirect_to("http://www.example.com/de/dict?q=xuexiao"))
      expect(newcomer.reload).to(have_attributes(locale: "de", language_chosen?: true))
      expect(welcomes.pluck(:locale)).to(eq(%w[de]))

      get("/de/dict")
      expect(dialog).to(be_nil)

      post("/locale/ru", headers: {"HTTP_REFERER" => "http://www.example.com/de/dict"})
      expect(welcomes.count).to(eq(1))
    end

    it "counts confirming the guessed language as the choice" do
      post("/locale/vi", headers: {"HTTP_REFERER" => "http://www.example.com/vi/desk"})

      expect(newcomer.reload).to(have_attributes(locale: "vi", language_chosen?: true))
      get("/vi/desk")
      expect(dialog).to(be_nil)
    end

    it "still moves to the chosen language when the welcome letter cannot be sent" do
      allow(Reminders::Dispatch).to(receive(:welcome).and_raise(StandardError, "smtp down"))

      post("/locale/id", headers: {"HTTP_REFERER" => "http://www.example.com/vi/desk"})

      expect(response).to(redirect_to("http://www.example.com/id/desk"))
      expect(newcomer.reload.language_chosen?).to(be(true))
    end
  end

  it "never asks an account that finished the questionnaire long ago without a language" do
    veteran = create(:user, prefs: {"goal" => "tocfl", "start_level" => "characters"}, created_at: 2.years.ago)
    sign_in(veteran)

    get("/en/dict")

    expect(dialog).to(be_nil)
  end

  it "asks an older account that has a goal but never got to the starting point" do
    sign_in(create(:user, prefs: {"goal" => "classes"}, created_at: 1.year.ago))

    get("/en/dict")

    expect(dialog).to(be_present)
  end

  it "stays out of an admin's way while looking through a new account" do
    sign_in(create(:user, :admin, locale: "en"))
    post(admin_impersonate_path(newcomer))

    get("/en/dict")

    expect(response).to(have_http_status(:ok))
    expect(dialog).to(be_nil)
  end
end

RSpec.describe "Choosing a language after signing up", :no_auth do
  before { OmniAuth.config.test_mode = true }

  after do
    OmniAuth.config.mock_auth[:google_oauth2] = nil
    OmniAuth.config.test_mode = false
  end

  it "asks even when the page the account signed up on was already in that language" do
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2",
      uid: "guid-vi-page",
      info: {email: "vi-page@example.com", name: "Learner"},
      credentials: {token: "t", refresh_token: "r", expires_at: 2.hours.from_now.to_i}
    )
    headers = {"Accept-Language" => "vi-VN,vi;q=0.9", "CF-IPCountry" => "VN"}

    post("/auth/google_oauth2?intent=sign_in&locale=vi", headers:)
    follow_redirect!(headers:)
    follow_redirect!(headers:)

    user = User.find_by(google_uid: "guid-vi-page")
    expect(user).to(have_attributes(locale: "vi", language_chosen?: false))
    expect(response.body).to(include("id=\"language-dialog\"", I18n.t("language_step.heading", locale: :vi)))
    expect(ReminderDelivery.where(user:)).to(be_empty)
  end
end
