# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Continuing the current lesson" do
  before { use_course_fixture(CourseTasksFixture::DATA) }

  def page = Nokogiri::HTML(response.body)

  let(:hello) { Huayu::CourseLessons.find("hello") }
  let(:where_from) { Huayu::CourseLessons.find("where-from") }

  it "labels the course line «Continue» with the tab and the tasks left for the current lesson" do
    CourseCompletion.progress(
      user: current_user,
      lesson: hello,
      tab: "grammar",
      answers: {hello.counted_keys.first => true}
    )
    get("/course")

    link = page.at_css("a[href$='/course/hello#grammar']")
    expect(link.text).to(include("#{I18n.t("course.continue")}:", I18n.t("course.tasks_left", count: 2)))
  end

  it "keeps the old label and no count when nothing is current" do
    get("/course")

    link = page.at_css("a[href$='/course/hello']")
    expect(link.text).to(include("#{I18n.t("course.resume")}:"))
    expect(link.text).not_to(include(I18n.t("course.tasks_left", count: 3)))
  end

  it "puts the current lesson in the guided hero once the pre-course is skipped, not before" do
    use_starter_fixture
    user = sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "zero"}))
    CourseCompletion.progress(user:, lesson: where_from, tab: "words", answers: {})
    get("/desk")
    expect(page.at_css("section.bg-brand-soft #precourse")).to(be_present)

    Learn::Starter.new(user).skip!
    get("/desk")

    hero = page.at_css("section.bg-brand-soft")
    expect(hero.at_css("#precourse")).to(be_nil)
    expect(hero.css("a").map { |link| [link.text, link["href"]] }).to(
      include([I18n.t("course.continue"), "/en/course/where-from#words"])
    )
    expect(hero.text).to(include("Lesson 2. Where from"))
  end

  it "shows one «Continue» link on the home card for the current lesson" do
    user = sign_in(create(:user, prefs: {"goal" => "tocfl", "start_level" => "zhuyin"}))
    CourseCompletion.progress(user:, lesson: where_from, tab: "text", answers: {})
    get("/desk")

    links = page.css("a[href*='/course/where-from']")
    expect(links.map { |link| link["href"] }).to(eq(["/en/course/where-from#text"]))
    expect(links.first.text).to(include(I18n.t("course.continue")))
  end
end
