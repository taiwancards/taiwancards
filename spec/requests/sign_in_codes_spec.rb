# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sign-in by email code", :no_auth do
  def ask_code(email, locale: "en", headers: {}, **extra)
    post("/#{locale}/login/code", params: {email:, **extra}, headers:)
  end

  def last_code = ActionMailer::Base.deliveries.last.subject[/\d{6}/]

  def enter(code, locale: "en") = post("/#{locale}/login/code/verify", params: {otp: code})

  before { ActionMailer::Base.deliveries.clear }

  it "leads with Google and keeps the email form folded until it is asked for" do
    get("/en/login", params: {by: "email"})
    expect(response.parsed_body.at_css("details#email-sign-in")["open"]).not_to(be_nil)

    get("/en/login")
    page = response.parsed_body
    expect(page.at_css("details#email-sign-in")["open"]).to(be_nil)
    expect(page.at_css("form[action='/en/login/code'] input[type=email][name=email]")).to(be_present)
    expect(page.at_css("form[action^='/auth/google_oauth2']")).to(be_present)
  end

  it "creates a verified account from a new address and signs it in" do
    ask_code("New.Learner@Example.com", locale: "vi")

    expect(response).to(redirect_to(login_code_path(locale: "vi")))
    mail = ActionMailer::Base.deliveries.sole
    expect(mail.to).to(eq(["new.learner@example.com"]))
    expect(mail.text_part.body.to_s).to(include(last_code))

    enter(last_code, locale: "vi")

    user = User.find_by(email: "new.learner@example.com")
    expect(user).to(have_attributes(locale: "vi", google_uid: nil))
    expect(user.verified?).to(be(true))
    expect(response).to(redirect_to(desk_path(locale: "vi")))
    expect(flash[:notice]).to(eq(I18n.t("auth.signed_up", locale: :vi)))
  end

  it "signs an existing Google account in by its address instead of making a second one" do
    google_user = create(:user, email: "both@example.com", google_uid: "g-both", google_email: "both@example.com")

    ask_code("both@example.com")
    enter(last_code)

    expect(User.where(email: "both@example.com").count).to(eq(1))
    expect(response).to(redirect_to(desk_path(locale: google_user.locale)))
    get("/en/profile")
    expect(response.body).to(include("both@example.com"))
  end

  it "finds the account by its Google address too" do
    create(:user, email: "work@example.com", google_email: "personal@gmail.com", google_uid: "g-p")

    ask_code("personal@gmail.com")
    enter(last_code)

    expect(User.count).to(eq(1))
    expect(flash[:notice]).to(eq(I18n.t("auth.signed_in")))
  end

  it "answers the same way whether or not an account exists" do
    create(:user, email: "known@example.com")

    ask_code("known@example.com")
    known = [response.status, response.location]
    ask_code("unknown@example.com")

    expect([response.status, response.location]).to(eq(known))
    expect(ActionMailer::Base.deliveries.size).to(eq(2))
  end

  it "merges with Google later: the same address through Google lands in the same account" do
    ask_code("later@example.com")
    enter(last_code)
    user = User.find_by(email: "later@example.com")
    delete("/en/logout")

    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2", uid: "g-later", info: {email: "later@example.com", name: "Later"},
      credentials: {token: "t", expires_at: 1.hour.from_now.to_i}
    )
    post("/auth/google_oauth2?intent=sign_in")
    follow_redirect!

    expect(User.count).to(eq(1))
    expect(user.reload.google_uid).to(eq("g-later"))
  ensure
    OmniAuth.config.mock_auth[:google_oauth2] = nil
    OmniAuth.config.test_mode = false
  end

  it "keeps the code out of the request log" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    expect(filter.filter("otp" => "123456")).to(eq("otp" => "[FILTERED]"))
  end

  it "rejects a wrong code without signing in" do
    ask_code("someone@example.com")
    enter(last_code == "000000" ? "111111" : "000000")

    expect(response).to(have_http_status(:unprocessable_content))
    expect(response.body).to(include(I18n.t("auth.code.wrong")))
    expect(User.find_by(email: "someone@example.com")).to(be_nil)
  end

  it "sends nothing for an invalid address and reopens the email form" do
    ask_code("nope")

    expect(response).to(redirect_to(login_path(locale: "en", by: "email")))
    expect(ActionMailer::Base.deliveries).to(be_empty)
  end

  it "sends nothing when the hidden trap field is filled" do
    ask_code("bot@example.com", nickname: "spam")

    expect(response).to(redirect_to(login_code_path(locale: "en")))
    expect(ActionMailer::Base.deliveries).to(be_empty)
    expect(SignInCode.count).to(eq(0))
  end

  it "says so when a code was just sent instead of sending another" do
    ask_code("twice@example.com")
    ask_code("twice@example.com")

    expect(ActionMailer::Base.deliveries.size).to(eq(1))
    expect(flash[:notice]).to(eq(I18n.t("auth.code.wait")))
  end

  it "points new addresses to Google when the daily limit is spent, but still lets existing accounts in" do
    allow(MailSettings).to(receive(:sign_in_daily_limit).and_return(0))
    create(:user, email: "regular@example.com")

    ask_code("late@example.com")
    expect(response).to(redirect_to(login_path(locale: "en")))
    expect(flash[:alert]).to(eq(I18n.t("auth.code.busy")))

    ask_code("regular@example.com")
    expect(response).to(redirect_to(login_code_path(locale: "en")))
    expect(ActionMailer::Base.deliveries.map(&:to)).to(eq([["regular@example.com"]]))
  end

  it "never sends a code to an admin account, which signs in with Google only" do
    owner = create(:user, :admin)

    ask_code(owner.email)

    expect(response).to(redirect_to(login_code_path(locale: "en")))
    expect(ActionMailer::Base.deliveries).to(be_empty)
    expect(SignInCode.count).to(eq(0))
  end

  it "refuses a code request sent from another site" do
    post("/en/login/code", params: {email: "victim@example.com"}, headers: {"Sec-Fetch-Site" => "cross-site"})

    expect(response).to(have_http_status(:forbidden))
    expect(SignInCode.count).to(eq(0))
  end

  it "forgets the code and says so when the letter cannot be sent" do
    allow(SignInCodeMailer).to(receive(:code).and_raise(Net::SMTPFatalError.new("554")))

    ask_code("nomail@example.com")

    expect(response).to(redirect_to(login_path(locale: "en")))
    expect(flash[:alert]).to(eq(I18n.t("auth.code.busy")))
    expect(SignInCode.count).to(eq(0))
  end

  it "confirms the address of an existing unconfirmed account" do
    user = create(:user, email: "unconfirmed@example.com", email_verified_at: nil)

    ask_code("unconfirmed@example.com")
    enter(last_code)

    expect(user.reload.verified?).to(be(true))
  end

  it "returns to the gated page behind the examples sign-in" do
    gated = "/en/sentences?q=%E5%AD%B8"
    ask_code("gate@example.com", headers: {"Referer" => "http://www.example.com/en/login/examples?return_to=#{CGI.escape(gated)}"})
    enter(last_code)

    expect(response).to(redirect_to(gated))
    expect(User.find_by(email: "gate@example.com").signup_from).to(eq("/sentences"))
  end

  it "returns to the page the person came from" do
    share_path = "/en/desks"
    get("/en/login", params: {return_to: share_path})
    ask_code("back@example.com")
    enter(last_code)

    expect(response).to(redirect_to(share_path))
  end

  it "needs an address before the code page" do
    get("/en/login/code")

    expect(response).to(redirect_to(login_path(locale: "en")))
  end

  it "sends a signed-in person to the desk" do
    sign_in(create(:user))

    get("/en/login/code")

    expect(response).to(redirect_to(desk_path(locale: "en")))
  end
end
