# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The tools of the course lesson text", :no_auth do
  before { use_course_fixture(CourseTasksFixture::DATA) }

  def page = Nokogiri::HTML(response.body)

  it "offers only the translation and grammar switches, pressed state filled, above the text" do
    get("/course/hello")

    text = page.at_css("#lesson-text .course-text")
    switches = text.css("button[data-action='layers#toggle']")
    expect(switches.map { |switch| switch["data-layer"] }).to(eq(%w[translation grammar]))
    expect(switches).to(all(satisfy { |switch| switch["aria-pressed"] == "false" && switch.at_css("svg") }))
    expect(switches.first["class"]).to(include("aria-pressed:bg-primary", "aria-pressed:text-primary-foreground"))
    expect(text.css("[data-action='reading#cycleSize'], [data-layer='focus'], [data-controller~='audio-rate']")).to(
      be_empty
    )
  end

  it "puts the order of the text tab right: previously, situation, the line you will say, text, checks" do
    get("/course/where-from")

    html = page.at_css("#lesson-text").to_html
    order = ["<details", "A neighbour asks.", "course-text"].map { |marker|
      html.index(marker)
    }
    expect(order.compact).to(eq(order.compact.sort))
    get("/course/hello")
    html = page.at_css("#lesson-text").to_html
    markers = [I18n.t("course.you_will_say"), "course-text", I18n.t("course.checks.title")]
    expect(markers.map { |marker| html.index(marker) }).to(eq(markers.map { |marker| html.index(marker) }.sort))
    expect(html).not_to(include(I18n.t("course.usage"), "Everyone is on LINE"))
  end
end
