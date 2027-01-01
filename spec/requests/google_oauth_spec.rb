# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Google OAuth", :no_auth do
  before { OmniAuth.config.test_mode = true }

  after do
    OmniAuth.config.mock_auth[:google_oauth2] = nil
    OmniAuth.config.test_mode = false
  end

  def mock_google(email:, uid:, name: "Learner")
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2",
      uid:,
      info: {email:, name:},
      credentials: {token: "access-token", refresh_token: "refresh-token", expires_at: 2.hours.from_now.to_i}
    )
  end

  it "signs in via Google and creates a verified account" do
    mock_google(email: "brand-new@example.com", uid: "guid-1")
    get("/auth/google_oauth2/callback")

    expect(response).to(redirect_to(desk_path))
    user = User.find_by(google_uid: "guid-1")
    expect(user).to(be_present)
    expect(user.verified?).to(be(true))
    expect(user.google_refresh_token).to(eq("refresh-token"))
  end

  it "attaches Google to an existing account pre-linked by google_email" do
    target = create(:user, google_email: "new.learner@example.com")
    mock_google(email: "new.learner@example.com", uid: "guid-2")

    get("/auth/google_oauth2/callback")

    expect(User.find_by(google_uid: "guid-2")).to(eq(target))
  end

  it "signs in as the chosen Google account from the login page instead of linking it" do
    owner = sign_in(create(:user))
    mock_google(email: "fresh@example.com", uid: "guid-login")

    post("/auth/google_oauth2?intent=sign_in")
    follow_redirect!

    fresh = User.find_by(google_uid: "guid-login")
    expect(fresh).to(have_attributes(email: "fresh@example.com"))
    expect(owner.reload.google_uid).not_to(eq("guid-login"))
  end

  it "gives a new account the interface language of the page it signed up from, not the browser's" do
    mock_google(email: "hanoi@example.com", uid: "guid-vi")

    post("/auth/google_oauth2?intent=sign_in&locale=vi", headers: {"Accept-Language" => "en-US,en;q=0.9"})
    follow_redirect!(headers: {"Accept-Language" => "en-US,en;q=0.9"})

    user = User.find_by(google_uid: "guid-vi")
    expect(user.locale).to(eq("vi"))
    expect(response).to(redirect_to(desk_path(locale: "vi")))
  end

  it "sends the welcome letter as soon as the language is chosen, in that language, and only once" do
    mock_google(email: "switcher-after@example.com", uid: "guid-later")

    post("/auth/google_oauth2?intent=sign_in&locale=en")
    follow_redirect!

    user = User.find_by(google_uid: "guid-later")
    expect(ReminderDelivery.where(user:)).to(be_empty)

    post("/locale/vi")
    expect(ReminderDelivery.where(user:).pluck(:trigger, :locale)).to(eq([%w[welcome vi]]))

    post("/start", params: {goal: "guided", level: "zero", known: "zero"})
    post("/locale/ru")
    expect(ReminderDelivery.where(user:).count).to(eq(1))
  end

  it "returns an existing account to its own language, whatever the page, browser or country says" do
    owner = create(:user, email: "returning@example.com", locale: "en")
    mock_google(email: "returning@example.com", uid: "guid-returning")

    post("/auth/google_oauth2?intent=sign_in&locale=vi")
    get("/auth/google_oauth2/callback", headers: {"CF-IPCountry" => "VN", "Accept-Language" => "vi-VN"})

    expect(response).to(redirect_to(desk_path(locale: "en")))
    expect(owner.reload.locale).to(eq("en"))
    expect(flash[:notice]).to(eq(I18n.t("auth.signed_in", locale: :en)))
  end

  it "does not let the country change the language of an existing account signing in on the default page" do
    owner = create(:user, email: "abroad@example.com", locale: "ru")
    mock_google(email: "abroad@example.com", uid: "guid-abroad")

    post("/auth/google_oauth2?intent=sign_in&locale=en")
    get("/auth/google_oauth2/callback", headers: {"CF-IPCountry" => "VN", "Accept-Language" => "en-US"})

    expect(response).to(redirect_to(desk_path(locale: "ru")))
    expect(owner.reload.locale).to(eq("ru"))
  end

  it "starts a new account from the visitor's country when the page language is only the default" do
    mock_google(email: "hanoi-en@example.com", uid: "guid-country")

    post("/auth/google_oauth2?intent=sign_in&locale=en")
    get("/auth/google_oauth2/callback", headers: {"CF-IPCountry" => "VN", "Accept-Language" => "en-US,en;q=0.9"})

    expect(User.find_by(google_uid: "guid-country").locale).to(eq("vi"))
    expect(response).to(redirect_to(desk_path(locale: "vi")))
  end

  it "falls back to the language picked in the switcher when the sign-in carries none" do
    mock_google(email: "switcher@example.com", uid: "guid-cookie")
    cookies[:locale] = "ru"

    get("/auth/google_oauth2/callback", headers: {"Accept-Language" => "en-US"})

    expect(User.find_by(google_uid: "guid-cookie").locale).to(eq("ru"))
  end

  it "keeps the language an existing account already chose" do
    create(:user, email: "settled@example.com", locale: "ru")
    mock_google(email: "settled@example.com", uid: "guid-settled")

    post("/auth/google_oauth2?intent=sign_in&locale=vi")
    follow_redirect!

    expect(User.find_by(google_uid: "guid-settled").locale).to(eq("ru"))
    expect(response).to(redirect_to(desk_path(locale: "ru")))
  end

  it "sends the interface language along with the Google sign-in" do
    get("/vi/login")

    expect(response.body).to(include("/auth/google_oauth2?intent=sign_in&amp;locale=vi"))
  end

  it "links Google to the currently logged-in account" do
    user = sign_in(create(:user))
    mock_google(email: "someone@example.com", uid: "guid-3")

    get("/auth/google_oauth2/callback")

    expect(response).to(redirect_to(profile_path))
    expect(user.reload.google_uid).to(eq("guid-3"))
  end

  it "refuses to link a Google account that already belongs to another account" do
    create(:user, google_uid: "guid-taken", email: "taken@example.com")
    user = sign_in(create(:user))
    mock_google(email: "taken@example.com", uid: "guid-taken")

    get("/auth/google_oauth2/callback")

    expect(response).to(redirect_to(profile_path))
    expect(flash[:alert]).to(eq(I18n.t("auth.google_taken")))
    expect(user.reload.google_uid).not_to(eq("guid-taken"))
  end

  it "refuses to link a Google account whose address is another account's sign-in address" do
    create(:user, email: "other.person@example.com", google_uid: nil)
    user = sign_in(create(:user))
    mock_google(email: "other.person@example.com", uid: "guid-fresh")

    get("/auth/google_oauth2/callback")

    expect(flash[:alert]).to(eq(I18n.t("auth.google_taken")))
    expect(user.reload.google_uid).not_to(eq("guid-fresh"))
  end

  it "redirects to login instead of 500 when saving the Google account raises" do
    allow(User).to(receive(:for_google).and_raise(ActiveRecord::RecordNotUnique.new("duplicate key")))
    mock_google(email: "racy@example.com", uid: "guid-4")

    get("/auth/google_oauth2/callback")

    expect(response).to(redirect_to(login_path))
  end

  it "keeps the text of an unexpected exception out of the failure redirect" do
    OmniAuth.config.mock_auth[:google_oauth2] = :"undefined method 'bytesize' for nil"

    get("/auth/google_oauth2/callback")

    expect(response.headers["Location"]).to(include("message=oauth_failed"))
    expect(response.headers["Location"]).not_to(include("bytesize"))
  end

  it "passes a failure reason of its own through untouched" do
    OmniAuth.config.mock_auth[:google_oauth2] = :access_denied

    get("/auth/google_oauth2/callback")

    expect(response.headers["Location"]).to(include("message=access_denied"))
  end
end
