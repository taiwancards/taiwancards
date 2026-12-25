# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Laws in daily life" do
  def page(path)
    get(path)
    expect(response).to(have_http_status(:ok))
    Nokogiri::HTML(response.body)
  end

  it "leads from the list to every topic and shows the phones" do
    document = page(laws_path)

    links = Huayu::EverydayLaw.topics.map { |topic| law_topic_path(topic:) }
    expect(document.css("main a").pluck("href")).to(include(*links))
    expect(document.css("#phones a").pluck("href")).to(include("tel:110", "tel:1990"))
  end

  it "puts the meaning first, then the article and the link to the official page" do
    document = page(law_topic_path(topic: "housing"))

    article = document.at_css("#rental-deposit")
    expect(article.text).to(match(/two months|2 months/))
    expect(article.at_css("[lang=zh-TW]").text.gsub(/\s/, "")).to(include("押金之金額"))
    expect(article.css("a").pluck("href")).to(include(a_string_starting_with("https://law.moj.gov.tw/")))
  end

  it "answers 404 for an unknown topic" do
    get("/laws/nothing")

    expect(response).to(have_http_status(:not_found))
  end
end
