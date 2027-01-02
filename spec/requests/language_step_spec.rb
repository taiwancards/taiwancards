# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Choosing a language on first entry" do
  let(:newcomer) { create(:user, :new_arrival, locale: "vi") }

  def dialog = response.parsed_body.at_css("#language-dialog")

  def welcomes = ReminderDelivery.where(user: newcomer, trigger: Reminders::Schedule::WELCOME)

  context("with a new account") do
    before { sign_in(newcomer) }

    it "explains every language in that language and moves on only by its own button, with nothing chosen ahead" do
      get("/vi/dict")

      expect(dialog.attributes).to(include("role", "aria-modal", "data-controller"))
      expect(dialog.at_css("#language-dialog-title").text).to(eq(I18n.t("language_step.heading", locale: :en)))

      choices = dialog.css("details[name='language']")
      expect(choices.pluck("lang")).to(eq(%w[en vi id ja de ru]))
      expect(choices.pluck("open")).to(all(be_nil))
      choices.each do |choice|
        code = choice["lang"]
        expect(choice.at_css("summary").text.strip).to(eq(I18n.t("locales.#{code}", locale: code)))
        expect(choice.at_css("p").text).to(eq(I18n.t("language_step.lede", locale: code)))
        expect(choice.at_css("form[action='/locale/#{code}'] button").text.strip).to(
          eq(I18n.t("language_step.confirm", locale: code))
        )
      end
      expect(dialog.css("button").size).to(eq(choices.size))
      expect(response.body).not_to(include("name=\"goal\""))
    end

    it "asks on the start page and on the home page too" do
      %w[/vi/start /vi/desk].each do |path|
        get(path)

        expect(dialog).to(be_present, path)
      end
    end

    it "stays on the same page in the chosen language and welcomes the account once" do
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

  it "asks an account that finished the questionnaire long ago without a language, and sends no late welcome" do
    veteran = create(:user, prefs: {"goal" => "tocfl", "start_level" => "characters"}, created_at: 2.years.ago)
    sign_in(veteran)

    get("/en/dict")
    expect(dialog).to(be_present)

    post("/locale/en", headers: {"HTTP_REFERER" => "http://www.example.com/en/dict"})
    get("/en/dict")
    expect(dialog).to(be_nil)
    expect(ReminderDelivery.where(user: veteran)).to(be_empty)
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
    expect(response.body).to(include("id=\"language-dialog\"", I18n.t("language_step.confirm", locale: :vi)))
    expect(ReminderDelivery.where(user:)).to(be_empty)
  end
end
