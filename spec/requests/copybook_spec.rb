# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Stroke guide", :no_auth do
  let(:unused) { "挑折" }

  def page = Nokogiri::HTML5(response.body)

  def cards = page.css("article[data-stroke]")

  def card(name) = page.at_css("article[data-stroke='#{name}']")

  it "lists the official 31 strokes in their four groups and in the official order" do
    get("/en/copybook")

    expect(response).to(have_http_status(:ok))
    expect(cards.size).to(eq(31))
    expect(cards.first["data-stroke"]).to(eq("點"))
    expect(cards.last["data-stroke"]).to(eq("捺"))
    expect(page.css("h2 .base").map(&:text)).to(eq(%w[點 橫 豎 撇]))
  end

  it "draws each example from the Ministry outlines with the one stroke marked" do
    get("/en/copybook")

    Huayu::StrokeGuide.strokes.select(&:example).each do |stroke|
      paths = card(stroke.text).css("svg path")

      expect(paths.pluck("d")).to(eq(stroke.outlines), stroke.text)
      expect(paths.filter_map.with_index(1) { |path, number| number if path["class"] }).to(
        eq([stroke.position]),
        stroke.text
      )
    end
  end

  it "leaves the picture out for the one stroke no character uses" do
    get("/en/copybook")

    expect(cards.reject { |node| node.at_css("svg") }.pluck("data-stroke")).to(eq([unused]))
    expect(card(unused).text).not_to(include(I18n.t("stroke_guide.confusion")))
  end

  it "speaks every edition's own language and marks both readings for the switch" do
    Locales::ALL.each do |locale|
      get("/#{locale}/copybook")

      expect(page.at_css("h1").text).to(eq(I18n.t("stroke_guide.title", locale:)))
      expect(cards.text).to(
        include(HanScript.plain(Huayu::StrokeGuide::DATA.value["strokes"].last["how"][Locales.key(locale)]))
      )
      expect(page.css("article p.pinyin").size).to(eq(31), locale)
      expect(page.css("article ruby.zy").size).to(eq(cards.pluck("data-stroke").join.size), locale)
    end
  end

  it "leads to the practice sheets" do
    get("/en/copybook")

    expect(page.css("header a").pluck("href")).to(include("/en/copybook/sheet"))
  end
end
