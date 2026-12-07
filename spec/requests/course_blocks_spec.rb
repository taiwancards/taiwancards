# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Course lessons with written blocks" do
  before do
    Huayu::CourseProgress.forget_words!
    use_course_fixture(CourseFixture::BLOCK_DATA)
  end

  after { Huayu::CourseProgress.forget_words! }

  def page = Nokogiri::HTML(response.body)

  def text_area = page.at_css("[data-controller~='reading']")

  it "draws every block kind in the order of the lesson, inside the reading tools" do
    get("/en/course/notice-board")

    expect(response).to(have_http_status(:ok))
    kinds = text_area.css(".notice-sheet, .course-sign, .course-chat, .form-sheet, .course-announce, .course-page")
    expect(kinds.map { |node| node["class"][/course-(notice|sign|chat|form|announce|page)/, 1] }).to(
      eq(%w[notice sign chat form announce page form])
    )
    expect(text_area.css(".rounded-2xl .reading-text").first.text).to(include("你看樓下的公告了嗎？"))
  end

  it "gives a written line the same word taps, line translation and reading line as a spoken one" do
    get("/en/course/notice-board")

    item = text_area.css(".course-notice .reading-line").find { |line| line.text.include?("本週六") }
    expect(item["data-reading-target"]).to(eq("line"))
    expect(item.css("[data-analyzer-target='word']")).not_to(be_empty)
    expect(item.at_css("button.line-translate")).to(be_present)
    expect(item.at_css(".layer-translation").text).to(eq("No water this Saturday from 9 a.m. to 3 p.m."))
  end

  it "styles a notice, a sign, a chat, a form, a broadcast and a page as what they are" do
    read_in("ru")
    get("/ru/course/notice-board")

    notice = text_area.at_css(".course-notice")
    expect(notice.at_css(".notice-kind").text).to(eq("公告"))
    expect(notice.at_css(".course-notice-closing").text).to(include("造成不便"))
    expect(notice.text).to(include("Висит у лифта.", "管理委員會"))
    expect(text_area.at_css(".course-sign-station figcaption").text).to(eq("На платформе"))
    expect(text_area.css(".course-chat-item").map { |item| item["class"][/course-chat-(me|other)/, 1] }).to(
      eq(%w[other me])
    )
    expect(text_area.css(".course-chat-time").map(&:text)).to(eq(%w[18:02 18:05]))
    expect(text_area.at_css(".course-chat-head").text).to(include("LINE", "302室友"))
    expect(text_area.at_css(".course-announce-head").text).to(include("Объявление"))
    expect(text_area.at_css(".course-page-diary .course-page-signature [data-persona-slot='name']")).to(be_present)
  end

  it "draws a paper order sheet with its fields, ticked boxes, prices and handwriting, and no inputs" do
    get("/en/course/notice-board")

    sheet = text_area.at_css(".course-form-order_sheet")
    expect(sheet.css(".course-field-label").map(&:text)).to(eq(%w[桌號 用餐方式]))
    expect(sheet.css(".course-field-value").map(&:text)).to(eq(["5", "■內用　□外帶"]))
    expect(sheet.css(".course-form-row .course-price").map(&:text)).to(eq(%w[50／70 40 40]))
    expect(sheet.css(".course-box").map { |box| [box.text, box["class"].include?("is-ticked")] }).to(
      eq([["✓", true], ["", false], ["2", true], ["", false]])
    )
    expect(sheet.at_css(".course-ink").text).to(include("不要辣"))
    expect(sheet.css("input, select, textarea")).to(be_empty)
  end

  it "fills a block from /notices when it names one" do
    get("/en/course/notice-board")

    slip = text_area.at_css(".course-form-slip")
    expect(slip.at_css(".form-kind").text).to(eq("電子發票證明聯"))
    expect(slip.css(".course-field-label").map(&:text)).to(include("發票號碼", "載具"))
  end

  it "lists the words glossed for a block without drilling them" do
    get("/en/course/notice-board")

    glosses = text_area.at_css("details.course-glosses")
    expect(glosses.at_css("dt").text).to(eq("住戶"))
    expect(glosses.at_css("dd").text).to(eq("residents"))
  end

  it "shows a cloze on a notice as the notice with the gap, and keeps the answer out of it" do
    get("/en/course/notice-board")

    task = page.at_css("[data-course-task-kind-value='cloze']")
    gapped = task.at_css(".course-task-block .course-notice")
    expect(gapped.text).to(include("本週六上午九點到下午三點＿＿。", "停水通知"))
    expect(gapped.text).not_to(include("下午三點停水"))
    expect(gapped.css("[data-analyzer-target], button.line-translate, .layer-translation")).to(be_empty)
    expect(page.at_css("[data-course-task-kind-value='reply'] .course-task-block")).to(be_nil)
  end

  it "lists the links to the Taiwan sections next to the culture note, without the note shown above" do
    get("/en/course/notice-board")

    links = page.css("nav[aria-label='More about this'] a")
    expect(links.map { |link| link["href"] }).to(
      eq(
        [
          "/en/culture#line-app",
          "/en/notices/home#water_outage",
          "/en/everyday?area=food&tag=%E9%BA%B5%E9%A3%9F",
          "/en/phrases?scene=eatery",
          "/en/metro"
        ]
      )
    )
    expect(links.first.text).to(include("Everyone is on LINE"))
    expect(page.text).to(include("Go late and go hungry."))
  end

  it "takes the key line from the block it names" do
    get("/en/course/notice-board")

    expect(page.at_css("#lesson-text").text).to(include("看了，星期六停水。", "I have. No water on Saturday."))
  end
end
