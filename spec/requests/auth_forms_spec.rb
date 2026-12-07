# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Auth forms", :no_auth do
  def nested_forms?(html)
    depth = 0
    html.scan(/<\/?form\b/) do |tag|
      depth += tag.start_with?("</") ? -1 : 1
      return true if depth > 1
    end

    false
  end

  it "keeps the Google button out of the login form" do
    get("/login")

    expect(response.body).to(include("/auth/google_oauth2"))
    expect(nested_forms?(response.body)).to(be(false))
  end

  it "offers the other interface languages as flags next to the Google button" do
    get("/vi/login")

    expect(response.body).to(include("hreflang=\"ru\"", "hreflang=\"en\"", "href=\"/ru/login\"", "href=\"/en/login\""))
  end

  it "keeps the Google button out of the signup form" do
    get("/signup")

    expect(response.body).to(include("/auth/google_oauth2"))
    expect(nested_forms?(response.body)).to(be(false))
  end

  it "says next to the Google button that the terms apply, with links to both documents" do
    get("/en/login")

    page = Nokogiri::HTML5(response.body)
    form = page.at_css("form[action^='/auth/google_oauth2']")
    note = form.next_element

    expect(note["id"]).to(eq("sign-in-terms"))
    expect(note.text.squish).to(
      eq("By signing in you accept the Terms of Service. The Privacy Policy explains what is stored and why.")
    )
    expect(note.css("a").map { it["href"] }).to(eq(["/en/terms", "/en/privacy"]))
  end

  it "says it in the interface language" do
    get("/ja/login")

    note = Nokogiri::HTML5(response.body).at_css("#sign-in-terms")

    expect(note.css("a").map { it.text }).to(
      eq([I18n.t("terms.title", locale: :ja), I18n.t("privacy.title", locale: :ja)])
    )
    expect(note.css("a").map { it["href"] }).to(eq(["/ja/terms", "/ja/privacy"]))
  end

  def text_of(html)
    html.gsub(/<[^>]+>/, "").gsub(/\s+/, " ")
  end
end
