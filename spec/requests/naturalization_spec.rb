# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Naturalization", :no_auth do
  def html = Nokogiri::HTML5(response.body)

  it "shows the steps and links every fact to its official page in each language" do
    Locales::ALL.each do |locale|
      get("/#{locale}/naturalization")

      expect(response).to(have_http_status(:ok))
      expect(html.css("[id^=step-]").size).to(eq(8))
      expect(html.css("[id^=route-]").size).to(eq(7))
      expect(html.css("a[href^='https://law.moj.gov.tw']").size).to(be > 30)
      expect(response.body).not_to(match(/translation[ _]missing/i))
    end
  end

  it "turns the written questions into a quiz, one topic a page" do
    get("/en/naturalization/written/residence")

    expect(html.css("[data-controller='course-task']").size).to(eq(9))
    expect(html.at_css("#w50 .notice-note").text).to(include("30 days"))
    expect(html.css("#w49 button").size).to(eq(3))
  end

  it "shows the four signs of the question that asks about pictures" do
    get("/en/naturalization/written/environment")

    expect(html.css("#w209 img").size).to(eq(4))
  end

  it "keeps the oral answers folded" do
    get("/en/naturalization/oral/government")

    expect(html.css("li details").size).to(eq(html.css("li[id^=o]").size))
  end

  it "answers 404 to an unknown topic" do
    get("/en/naturalization/written/weather")

    expect(response).to(have_http_status(:not_found))
  end

  it "draws twenty questions and marks them" do
    get("/en/naturalization/test")

    numbers = html.css("input[type=hidden][name^=answers]").map { |input| input["name"][/\d+/].to_i }
    expect(numbers.uniq.size).to(eq(20))

    answers = numbers.to_h { |number| [number, Huayu::Naturalization.find("written", number).key] }
    get("/en/naturalization/test/result", params: {answers:})
    expect(html.at_css("h2").text).to(eq("100 out of 100"))

    get("/en/naturalization/test/result", params: {answers: answers.merge(numbers.first => 0)})
    expect(html.at_css("h2").text).to(eq("95 out of 100"))
    expect(response.body).to(include("No answer given."))
  end

  it "sends a broken set of answers back to a new test" do
    get("/en/naturalization/test/result", params: {answers: {"1" => "1"}})

    expect(response).to(redirect_to("/en/naturalization/test"))
  end
end
