# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Cookie lifetime", :no_auth do
  let(:user) { create(:user) }

  def set_cookie_line(name) = Array(response.headers["Set-Cookie"]).flat_map { it.split("\n") }.grep(/\A#{name}=/).sole

  def expiry_of(name) = Time.httpdate(set_cookie_line(name)[/expires=([^;]+)/i, 1])

  def written?(name) = Array(response.headers["Set-Cookie"]).flat_map { it.split("\n") }.grep(/\A#{name}=/).any?

  def old_style_sign_in(user)
    jar = ActionDispatch::Request.new(Rails.application.env_config.deep_dup).cookie_jar
    jar.signed.permanent[:user_id] = {value: user.id, httponly: true, same_site: :lax}
    cookies[:user_id] = jar[:user_id]
  end

  it "keeps a sign-in for one year" do
    freeze_time do
      sign_in(user)

      expect(expiry_of(:user_id)).to(be_within(1.minute).of(1.year.from_now))
      expect(set_cookie_line(:user_id)).to(include("httponly", "samesite=lax"))
    end
  end

  it "leaves the sign-in alone within a day" do
    sign_in(user)

    travel(20.hours) { get(desk_path) }

    expect(response).to(have_http_status(:ok))
    expect(written?(:user_id)).to(be(false))
  end

  it "renews the sign-in a day later" do
    sign_in(user)

    travel(25.hours) do
      get(desk_path)

      expect(response).to(have_http_status(:ok))
      expect(expiry_of(:user_id)).to(be_within(1.minute).of(1.year.from_now))
    end

    get(desk_path)

    expect(response).to(have_http_status(:ok))
    expect(written?(:user_id)).to(be(false))
  end

  it "accepts a sign-in issued before the lifetime existed and renews it" do
    old_style_sign_in(user)

    freeze_time do
      get(desk_path)

      expect(response).to(have_http_status(:ok))
      expect(expiry_of(:user_id)).to(be_within(1.minute).of(1.year.from_now))
    end
  end

  it "renews nothing on a publicly cached guest page" do
    get("/grammar")

    expect(response.headers["Cache-Control"]).to(include("public"))
    expect(response.headers["Set-Cookie"]).to(be_blank)
  end

  it "remembers the interface language for one year" do
    freeze_time do
      post(locale_path(code: "de"))

      expect(expiry_of(:locale)).to(be_within(1.minute).of(1.year.from_now))
    end
  end

  it "remembers the dictionary detail level for one year" do
    sign_in(user)

    freeze_time do
      post(detail_pref_path, params: {mode: DetailLevelHelper::DETAIL_MODES.last})

      expect(expiry_of(DetailLevelHelper::DETAIL_COOKIE)).to(be_within(1.minute).of(1.year.from_now))
    end
  end
end
