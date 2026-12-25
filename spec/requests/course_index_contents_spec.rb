# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The course index as a table of contents" do
  before { use_course_fixture(CourseTasksFixture::DATA) }

  def page = Nokogiri::HTML(response.body)

  def card(slug) = page.css("a[href$='/course/#{slug}']").first.ancestors(".relative").first

  let(:hello) { Huayu::CourseLessons.find("hello") }

  it "lists the grammar of a lesson as Mandarin chips that open the point in the lesson", :no_auth do
    grammar = Huayu::GrammarLessons.find("ma")
    get("/course")

    chips = card("hello").css("a[href*='#grammar-']")
    expect(chips.map { |chip| [chip.text, chip["href"].split("/course/").last, chip["aria-label"]] }).to(
      eq([[grammar.head, "hello#grammar-ma", grammar.title(I18n.locale)]])
    )
    expect(chips.first["lang"]).to(eq("zh-TW"))
    expect(card("where-from").css("a[href*='#grammar-']")).to(be_empty)
  end

  it "keeps the card valid: one stretched link to the lesson and no link inside a link", :no_auth do
    get("/course")

    expect(page.css("a a")).to(be_empty)
    link = page.css("a[href$='/course/hello']").first
    expect(link["class"]).to(include("after:absolute", "after:inset-0"))
    expect(card("hello").at_css(".relative.z-10 a[href*='#grammar-ma']")).to(be_present)
  end

  it "marks a started lesson only once a task is answered, muted, and a completed one in green" do
    CourseCompletion.progress(user: current_user, lesson: hello, tab: "text", answers: {})
    get("/course/stages/novice1")
    expect(card("hello").text).not_to(include("0/3"))

    CourseCompletion.progress(
      user: current_user,
      lesson: hello,
      tab: "text",
      answers: [hello.checks.first.key, *hello.counted_keys.first(2)].index_with(true)
    )
    get("/course/stages/novice1")
    mark = card("hello").css("span").find { |span| span.text == "2/3" }
    expect(mark["class"]).to(include("text-muted-foreground"))
    expect(mark["class"]).not_to(include("emerald"))

    CourseCompletion.record(user: current_user, slug: "where-from", score: 1, total: 1)
    get("/course/stages/novice1")
    expect(card("where-from").at_css(".text-emerald-600").text).to(eq("✓ 1/1"))
  end
end
