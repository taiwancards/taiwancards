# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Place links" do
  def place(text, county, township, kind: "settlement")
    Place.create!(text:, county:, township:, kind:, trust: "page", pinyin: "jiǔ fèn", zhuyin: "ㄐㄧㄡˇ ㄈㄣˋ")
  end

  before do
    place("九份", "新北市", "瑞芳區")
    place("九份", "苗栗縣", "獅潭鄉")
    place("九份", "苗栗縣", "西湖鄉")
    place("九份下", "彰化縣", "永靖鄉")
  end

  it "opens every place found by the search" do
    get("/search", params: {q: "九份"})

    page = Nokogiri::HTML(response.body)
    expect(page.css("[data-places] a").map { |link| CGI.unescape(link["href"]) }).to(
      eq(%w[/en/dict/九份 /en/dict/九份下])
    )
  end

  it "names every location of a place on its own page" do
    get("/dict/#{ERB::Util.url_encode("九份")}")

    page = Nokogiri::HTML(response.body)
    expect(page.at_css("h1").text).to(eq("九份"))
    expect(page.css("[data-place-regions] > li").size).to(eq(2))
    expect(page.at_css("[data-place-regions]").text).to(include("獅潭鄉", "西湖鄉", "瑞芳區"))
    expect(page.css("[data-places] a").map { |link| CGI.unescape(link["href"]) }).to(eq(["/en/dict/九份下"]))
  end

  it "lists the namesakes under a dictionary entry" do
    create(:lexeme, kind: :word, text: "九份")

    get("/dict/#{ERB::Util.url_encode("九份")}")

    expect(Nokogiri::HTML(response.body).css("[data-place-regions] > li").size).to(eq(2))
  end
end
