# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Culture notes" do
  before { use_course_fixture }

  def page = Nokogiri::HTML(response.body)

  it "lists a note shared by two lessons once, under the stage of the first, with links to both", :no_auth do
    get("/en/culture")

    expect(response).to(have_http_status(:ok))
    expect(response.headers["Cache-Control"]).to(include("public"))
    note = page.at_css("section#novice1 article#line-app")
    expect(page.css("article#line-app").size).to(eq(1))
    expect(note.text).to(include("Everyone is on LINE"))
    expect(note.css("a").map { |link| link["href"] }).to(eq(%w[/en/course/hello /en/course/where-from]))
  end

  it "puts a note no lesson links to last, under a neutral heading", :no_auth do
    get("/en/culture")

    section = page.at_css("section#more")
    expect(section.at_css("h2").text).to(eq(I18n.t("culture.more")))
    expect(section.at_css("article#night-markets").text).to(include("Night markets"))
    expect(page.css("section[id]").last["id"]).to(eq("more"))
  end

  it "keeps the reader's language in the lesson links" do
    read_in("ru")
    get("/ru/culture")

    expect(response.body).to(include("/ru/course/hello"))
  end
end
