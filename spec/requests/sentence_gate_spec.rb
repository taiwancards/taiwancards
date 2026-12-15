# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sentences behind the sign-in", :no_auth do
  let(:sentence) { create(:lexeme, :sentence, text: "我們學校很大。", segments: %w[我們 學校 很 大 。]) }
  let(:page) { "/ru/sentences/#{sentence.public_id}" }
  let(:gate) { "/ru/login/examples?return_to=#{page}" }

  before do
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2",
      uid: "uid-gate",
      info: {email: "gate@example.com", name: "Test"},
      credentials: {token: "t", refresh_token: "r", expires_at: 2.hours.from_now.to_i}
    )
  end

  after do
    OmniAuth.config.mock_auth[:google_oauth2] = nil
    OmniAuth.config.test_mode = false
  end

  def sign_in_from(address)
    post(
      "/auth/google_oauth2?intent=sign_in&locale=ru",
      headers: {"HTTP_REFERER" => "http://www.example.com#{address}"}
    )
    follow_redirect!
  end

  def guarding_forgery
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "turns a guest away from one sentence, the list and a filtered list, naming the page they wanted" do
    [page, "/ru/sentences", "/ru/sentences?word=%E5%AD%B8%E6%A0%A1&page=2"].each do |address|
      get(address)

      expect(response).to(redirect_to(login_examples_path(locale: :ru, return_to: address)))
    end
  end

  it "opens the very sentence a newcomer asked for as soon as they register" do
    sign_in_from(gate)

    expect(response).to(redirect_to(page))
    follow_redirect!
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(sentence.text))
  end

  it "opens it for an existing account too, whatever page the session remembered before" do
    create(:user, email: "gate@example.com", locale: "ru")
    get("/ru/practice")

    sign_in_from(gate)

    expect(response).to(redirect_to(page))
  end

  it "keeps the whole filtered address through the sign-in" do
    get("/ru/sentences?word=%E5%AD%B8%E6%A0%A1&page=2")
    sign_in_from(URI(response.location).request_uri)

    expect(response).to(redirect_to("/ru/sentences?word=%E5%AD%B8%E6%A0%A1&page=2"))
  end

  it "remembers the sentence when the sign-in goes through the ordinary login page or fails once" do
    get("/ru/login", headers: {"HTTP_REFERER" => "http://www.example.com#{gate}"})
    sign_in_from("/ru/login")
    expect(response).to(redirect_to(page))

    reset!
    get("/auth/failure", params: {message: "access_denied", origin: "http://www.example.com#{gate}"})
    sign_in_from("/ru/login")
    expect(response).to(redirect_to(page))
  end

  it "refuses to send anyone to a stranger's address" do
    sign_in_from("/ru/login/examples?return_to=//evil.example.org/steal")

    expect(response).to(redirect_to(desk_path(locale: :ru)))
  end

  it "takes somebody already signed in straight to the sentence" do
    sign_in(create(:user, locale: "ru"))
    get(gate)

    expect(response).to(redirect_to(page))
  end

  it "is one page for every sentence, so a shared cache can hold it" do
    guarding_forgery { get(gate) }

    expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))
    expect(response.headers["Set-Cookie"]).to(be_blank)
    expect(response.body).not_to(include(sentence.public_id))
    expect(response.body).not_to(include("authenticity_token"))
    expect(response.body).to(include(I18n.t("auth.examples_title", locale: :ru), "href=\"/vi/login/examples\""))
  end

  it "starts the sign-in without a token only for a form on this very site" do
    guarding_forgery do
      post("/auth/google_oauth2?intent=sign_in", headers: {"Sec-Fetch-Site" => "same-origin"})
      expect(response.location).to(include("/auth/google_oauth2/callback"))

      ["cross-site", "same-site", nil].each do |site|
        post("/auth/google_oauth2?intent=sign_in", headers: {"Sec-Fetch-Site" => site}.compact)
        expect(response.location).to(include("/auth/failure"), site.inspect)
      end
    end
  end

  it "still renders sentences for the offline packs" do
    html = Offline.while_rendering { Offline::Renderer.new.call("/sentences/#{sentence.public_id}", :ru) }

    expect(html).to(include(sentence.text))
  end
end
