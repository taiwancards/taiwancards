# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Page views", :no_auth do
  def hit(path, referrer: "", site: false, headers: {})
    post(
      "/hit",
      params: {path:, referrer:, site:}.to_json,
      headers: {
        "CONTENT_TYPE" => "text/plain",
        "User-Agent" => "Mozilla/5.0 (iPhone) Mobile",
        "Sec-Fetch-Site" => "same-origin",
        **headers
      }
    )
  end

  it "counts a view per day, page, source, device and country without a session" do
    2.times { hit("/ru/grammar/ba?x=1", referrer: "https://www.google.com/", headers: {"CF-IPCountry" => "tw"}) }

    expect(response).to(have_http_status(:no_content))
    expect(response.headers["Set-Cookie"]).to(be_blank)
    expect(PageView.sole).to(
      have_attributes(
        path: "/grammar/ba",
        locale: "ru",
        source: "search:google",
        device: "mobile",
        country: "TW",
        views: 2
      )
    )
  end

  it "tells the static site, internal moves and direct visits apart" do
    hit("/en/", site: true, referrer: "")
    hit("/en/dict", referrer: "http://www.example.com/en/desk")

    expect(PageView.pluck(:path, :source)).to(contain_exactly(["site:/", "direct"], ["/dict", "internal"]))
  end

  it "ignores anything that is not a path of ours" do
    hit("https://evil.example.org/")
    hit("/wp-admin/setup.php")
    post("/hit", params: "not json", headers: {"CONTENT_TYPE" => "text/plain"})
    post("/hit", params: "[1]", headers: {"CONTENT_TYPE" => "text/plain"})

    expect(PageView.count).to(eq(0))
  end

  it "counts a browser on our pages and leaves out bots and requests from anywhere else" do
    hit("/en/dict")
    hit(
      "/en/dict",
      headers: {"User-Agent" => "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"}
    )
    hit("/en/dict", headers: {"User-Agent" => "Mozilla/5.0 (Macintosh) Version/17.4 Safari/605.1.15 (Applebot/0.1)"})
    hit("/en/dict", headers: {"User-Agent" => ""})
    hit("/en/dict", headers: {"Sec-Fetch-Site" => "cross-site"})
    hit("/en/dict", headers: {"Sec-Fetch-Site" => nil})
    hit("/en/", site: true, headers: {"Sec-Fetch-Site" => "same-site"})

    expect(PageView.pluck(:path, :views)).to(contain_exactly(["/dict", 1], ["site:/", 1]))
  end

  it "keeps guests and signed-in visitors apart without loading the account" do
    hit("/en/dict")
    sign_in(create(:user))
    hit("/en/dict")

    expect(PageView.pluck(:path, :signed_in, :views)).to(contain_exactly(["/dict", false, 1], ["/dict", true, 1]))
  end

  it "does not take a forged user cookie for a signed-in visitor" do
    cookies[:user_id] = "1"
    hit("/en/dict")

    expect(PageView.sole.signed_in).to(be(false))
  end

  it "records the page of ours that sent a visitor to the login page" do
    hit("/en/login", referrer: "http://www.example.com/en/search?q=x")
    hit("/en/login", referrer: "http://www.example.com/en/characters/#{"a" * 180}")

    expect(PageView.pluck(:path, :via)).to(
      contain_exactly(["/login", "/search"], ["/login", "/characters/#{"a" * 180}"])
    )
  end

  it "records no entry for a foreign, unknown or oversized referrer" do
    hit("/en/login", referrer: "https://evil.example.org/en/search")
    hit("/en/login", referrer: "http://www.example.com/wp-admin")
    hit("/en/login", referrer: "http://www.example.com/en/characters/#{"a" * 190}")

    expect(PageView.where(path: "/login").pluck(:via).uniq).to(eq([""]))
  end

  it "records no entry for a page other than the login page" do
    hit("/en/dict", referrer: "http://www.example.com/en/search")

    expect(PageView.sole.via).to(eq(""))
  end

  it "shows the counts to an admin" do
    hit("/en/dict")
    sign_in(create(:user, :admin))

    get("/admin/traffic")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("/dict", "dict"))
  end

  it "shows an admin how many views came from guests and from signed-in visitors" do
    hit("/en/dict")
    sign_in(create(:user, :admin))
    2.times { hit("/en/dict") }

    get("/admin/traffic")

    expect(Admin::Traffic.new(days: 7).visitors).to(eq(true => 2, false => 1))
    expect(response.body).to(
      include(I18n.t("admin.traffic.visitors"), I18n.t("admin.traffic.guests"), I18n.t("admin.traffic.signed_in"))
    )
  end

  it "shows an admin which pages sent visitors to the login page" do
    2.times { hit("/en/login", referrer: "http://www.example.com/en/search?q=x") }
    hit("/en/login", referrer: "http://www.example.com/ru/dict")
    hit("/en/login")
    sign_in(create(:user, :admin))

    get("/admin/traffic")

    expect(Admin::Traffic.new(days: 7).entries).to(eq("/search" => 2, "/dict" => 1))
    expect(response.body).to(include(I18n.t("admin.traffic.entries"), "/search"))
  end
end
