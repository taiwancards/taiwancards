# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The tabbed course lesson" do
  let(:lesson) { Huayu::CourseLessons.find("hello") }

  before { use_course_fixture(CourseTasksFixture::DATA) }

  def page = Nokogiri::HTML(response.body)

  def root = page.at_css("[data-controller~='course-lesson']")

  def tab_names = page
    .css("[role='tablist'] [role='tab']")
    .map { |tab| tab["data-tab-name"] }
    .grep_v(/\A(list|life|later)\z/)

  it "puts the lesson into tabs on one tabs controller with fragments, one quiz over all of them" do
    get("/course/hello")

    expect(root["data-controller"]).to(eq("tabs course-lesson course-quiz"))
    expect(root["data-tabs-fragment-value"]).to(eq("true"))
    expect(root["data-lesson-store"]).to(eq("course-lesson:hello"))
    expect(tab_names).to(eq(%w[text culture words grammar exercises]))
    expect(page.css("[role='tabpanel'][id^='lesson-']").map { |panel| panel["id"] }).to(
      eq(tab_names.map { |name| "lesson-#{name}" })
    )
    expect(page.css("[data-controller~='course-quiz']").size).to(eq(1))
    expect(root["data-course-quiz-total-value"]).to(eq("3"))
    expect(JSON.parse(root["data-course-quiz-counted-value"])).to(
      eq(page.css("#lesson-exercises [data-task-id]").map { |task| task["data-task-id"] })
    )
    expect(page.css("[data-course-quiz-target='tally']").size).to(eq(1))
    expect(page.at_css("#lesson-exercises [data-course-quiz-target='tally']")).to(be_present)
  end

  it "keeps only the back link, the meta line and the titles above the tabs" do
    get("/course/hello")

    tabs = root
    above = tabs.xpath("preceding-sibling::*")
    expect(above.map(&:name)).to(eq(%w[div header]))
    expect(above.first.css("a").map { |link| link["id"] } - ["starter-hint"]).to(eq([nil]))
    expect(above.last.text).not_to(include("Your first evening in the flat."))
    expect(page.at_css("#lesson-text").text).to(include("Your first evening in the flat.", "我要喝茶，謝謝。"))
  end

  it "ends every panel but the last with one button to the next tab and keeps lesson links in the last" do
    get("/course/hello")

    panels = page.css("[role='tabpanel'][id^='lesson-']")
    panels.each_cons(2) do |panel, following|
      buttons = panel.css("button[data-action='tabs#jump']")
      expect(buttons.size).to(eq(1))
      expect(buttons.first["data-tab-name"]).to(eq(following["data-tab-name"]))
    end

    expect(panels.last.css("button[data-action='tabs#jump']")).to(be_empty)
    expect(
      page.css("a[href$='/course/where-from']").map { |link| link.ancestors("[role='tabpanel']").first["id"] }.uniq
    )
      .to(eq(["lesson-exercises"]))
  end

  it "drops the tabs a lesson has nothing for and still renders a lesson without the new tasks" do
    get("/course/where-from")

    expect(tab_names).to(eq(%w[text culture exercises]))
    expect(root["data-course-quiz-total-value"]).to(eq("0"))
    expect(page.css("[data-task-id]")).to(be_empty)
    expect(page.at_css("#lesson-text").text).to(include("A neighbour asks."))
  end

  it "has no tab about Taiwan where the lesson has no usage, note or link" do
    get("/course/scooters")

    expect(tab_names).not_to(include("culture"))
    expect(page.at_css("#lesson-text button[data-action='tabs#jump']")["data-tab-name"]).not_to(eq("culture"))
  end

  it "keeps the characters as a section inside the words, under the anchor the old tab had" do
    create(
      :lexeme,
      kind: :character,
      text: "你",
      readings: {"pinyin" => "nǐ", "zhuyin" => "ㄋㄧˇ"},
      data: {"etymology" => {"type" => "ideographic", "hint" => "a person"}}
    )
    get("/course/hello")

    expect(page.at_css("#lesson-words section#characters h3").text).to(eq(I18n.t("course.characters")))
    expect(tab_names).not_to(include("characters"))
  end

  it "tells the minutes of the lesson next to its number" do
    get("/course/hello")

    expect(page.at_css("header:has([data-course-lesson-score])").text.squish).to(
      include("Lesson 1 · #{lesson.minutes} min")
    )
  end

  it "lists the grammar points as details: numbered summary with formula and drill counter, first one open" do
    grammar = Huayu::GrammarLessons.find("ma")
    get("/course/hello")

    card = page.at_css("#lesson-grammar details#grammar-ma")
    expect(card["open"]).not_to(be_nil)
    summary = card.at_css("summary")
    expect(summary.css("span").map { |span| span.text.strip }).to(include("1.", grammar.title(:en)))
    expect(summary.text).to(include(grammar.formula_for(:en).to_s))
    expect(summary.at_css("a")).to(be_nil)
    expect(summary.at_css("[data-drill-counter]").key?("hidden")).to(be(true))
    expect(card.at_css(".grammar-prose")).to(be_present)
    expect(card.css("a").map { |link| link["href"] }).to(all(end_with("/grammar/ma")))
    expect(card.css("a").map(&:text)).to(eq([I18n.t("course.grammar_full")]))
    expect(card.css("[data-task-id]").size).to(eq(2))
    expect(card.css("ul.grammar-prose")).to(be_empty)
    expect(card.text).not_to(include(I18n.t("grammar.examples")))
  end

  it "renders the true-or-false checks at the end of the text tab" do
    get("/course/hello")

    check = page.at_css("#lesson-text [data-course-task-kind-value='truth']")
    expect(check["data-course-task-answer-value"]).to(eq("1"))
    expect(check["data-task-id"]).to(eq(lesson.checks.first.key))
    expect(check.text).to(include("安安想喝咖啡。", I18n.t("course.checks.true"), I18n.t("course.checks.false")))
    expect(check.at_css("[data-course-task-target='note']").key?("hidden")).to(be(true))
  end

  it "renders the retelling as one cloze over all its lines with the bank" do
    get("/course/hello")

    retelling = page.at_css("#lesson-exercises [data-controller='cloze']")
    expect(JSON.parse(retelling["data-cloze-answers-value"])).to(eq(%w[喝 茶]))
    expect(retelling["data-task-id"]).to(eq(lesson.retelling.key))
    expect(retelling.css("[data-cloze-target='word']").map(&:text)).to(match_array(%w[茶 喝 水]))
    expect(retelling.css("[data-cloze-target='gap'] template").map(&:inner_html)).to(eq(%w[喝 茶]))
    expect(retelling.css("[data-cloze-target='reveal']").map(&:text).join).to(include("An-an offers me a cup of tea."))
  end

  it "renders the drills of a grammar point inside its card" do
    get("/course/hello")

    cloze, order = page.css("#grammar-ma [data-controller='course-task']").to_a
    expect(cloze["data-course-task-kind-value"]).to(eq("cloze"))
    expect(cloze.text).to(include("你是老師＿＿？", "Are you a teacher?"))
    expect(cloze.css("span.whitespace-nowrap").map(&:text)).to(eq(["＿＿"]))
    options = cloze.css("[data-course-task-target='option']").map(&:text)
    expect(options).to(match_array(%w[嗎 呢 吧 很]))
    expect(options[cloze["data-course-task-answer-value"].to_i]).to(eq("嗎"))
    expect(order["data-course-task-kind-value"]).to(eq("order"))
    expect(JSON.parse(order["data-course-task-chunks-value"])).to(eq(%w[你 要 喝茶 嗎]))
    expect(order.css("[data-course-task-target='chunk']").map(&:text)).to(match_array(%w[你 要 喝茶 嗎 呢]))
    expect(order.css("[data-course-task-target='chunk']").map(&:text).first(4)).not_to(eq(%w[你 要 喝茶 嗎]))
    expect(order.text).to(include("？", "Do you want tea?"))
  end

  it "shuffles the same way on every load" do
    get("/course/hello")
    first = page.css("#grammar-ma [data-course-task-target]").map(&:text)
    Huayu::CourseLessons.reset!
    get("/course/hello")

    expect(page.css("#grammar-ma [data-course-task-target]").map(&:text)).to(eq(first))
  end

  describe "progress kept per lesson" do
    def place(slug = "hello", **params) = post("/course/#{slug}/place", params:, as: :json)

    def row(slug = "hello") = CourseCompletion.find_by(user: current_user, slug:)

    it "starts the lesson when it is opened, with no answer yet" do
      place(tab: "text")

      expect(response.parsed_body).to(eq("score" => 0, "total" => 6, "completed" => false))
      expect(row).to(have_attributes(tab: "text", answers: {}, score: 0, total: 6, completed_at: nil))
      expect(CourseCompletion.started.owned_by(current_user).pluck(:slug)).to(eq(["hello"]))
      expect(CourseCompletion.finished.owned_by(current_user)).to(be_empty)
    end

    it "keeps only answers the lesson has, lets the first answer win and drops an unknown tab" do
      first, second = lesson.task_keys.first(2)
      place(tab: "grammar", answers: {first => false, "zzz" => true, second => "yes"})
      place(tab: "nowhere", answers: {first => true, second => true})

      expect(row).to(have_attributes(tab: "grammar", answers: {first => false, second => true}, score: 1, total: 6))
    end

    it "completes the lesson once the exercises are answered, counts what was answered and keeps the answers" do
      place(tab: "text", answers: {lesson.checks.first.key => true})
      place(tab: "exercises", answers: lesson.counted_keys.drop(1).index_with(false))
      expect(row.completed_at).to(be_nil)

      place(tab: "exercises", answers: {lesson.counted_keys.first => true})

      expect(response.parsed_body).to(eq("score" => 2, "total" => 4, "completed" => true))
      expect(row).to(have_attributes(score: 2, total: 4))
      expect(row.answers.values.tally).to(eq(true => 2, false => 2))
      expect(row.completed_at).to(be_present)

      get("/course")
      expect(page.text).to(include("✓ 2/4"))
      get("/course/progress")
      expect(page.text).to(include("2/4 · 50%"))
    end

    it "does not hold the lesson open for the grammar or complete it by the grammar" do
      place(tab: "grammar", answers: (lesson.task_keys - lesson.counted_keys).index_with(true))
      expect(response.parsed_body).to(eq("score" => 3, "total" => 6, "completed" => false))

      place(tab: "exercises", answers: lesson.counted_keys.index_with(true))
      expect(response.parsed_body).to(eq("score" => 6, "total" => 6, "completed" => true))
    end

    it "completes an old started row with every exercise answered on the next visit, whatever tab it names" do
      CourseCompletion.create!(
        user: current_user,
        slug: "hello",
        total: 6,
        tab: "characters",
        answers: lesson.counted_keys.index_with(true)
      )
      get("/course/hello")
      expect(tab_names).not_to(include(root["data-lesson-tab"]))

      place(tab: "text", answers: {})
      expect(response.parsed_body).to(eq("score" => 3, "total" => 3, "completed" => true))
    end

    it "changes nothing on a completed lesson" do
      CourseCompletion.record(user: current_user, slug: "hello", score: 4, total: 6)
      stamp = row.updated_at
      place(tab: "words", answers: lesson.task_keys.index_with(true))

      expect(response.parsed_body).to(eq("score" => 4, "total" => 6, "completed" => true))
      expect(row).to(have_attributes(score: 4, tab: nil, answers: {}, updated_at: stamp))
    end

    it "is only a POST and only for a signed-in learner", :no_auth do
      expect(Rails.application.routes.recognize_path("/course/hello/place", method: :post)).to(include(action: "place"))
      expect { Rails.application.routes.recognize_path("/course/hello/place", method: :get) }.to(
        raise_error(ActionController::RoutingError)
      )
      expect { Rails.application.routes.recognize_path("/course/hello/done", method: :post) }.to(
        raise_error(ActionController::RoutingError)
      )
      post("/course/hello/place", params: {tab: "words"})
      expect(response).to(redirect_to(login_path))
      expect(CourseCompletion.count).to(eq(0))
    end

    it "hands a started lesson its answers and tab, and a completed one fresh tasks and no address to send to" do
      key = lesson.checks.first.key
      place(tab: "words", answers: {key => true})
      get("/course/hello")

      expect(JSON.parse(root["data-lesson-answers"])).to(eq(key => true))
      expect(root["data-lesson-tab"]).to(eq("words"))
      expect(root["data-lesson-store"]).to(eq("course-lesson:hello"))
      expect(root["data-course-lesson-place-url-value"]).to(end_with("/course/hello/place"))
      expect(page.at_css("[data-course-lesson-score]").key?("hidden")).to(be(true))

      place(tab: "words", answers: lesson.task_keys.index_with(true))
      get("/course/hello")
      expect(root["data-lesson-answers"]).to(be_nil)
      expect(root["data-lesson-store"]).to(be_nil)
      expect(root["data-course-lesson-place-url-value"]).to(be_nil)
      expect(page.at_css("[data-course-lesson-score]").text).to(include("✓ 6/6"))
    end

    it "has no save button, only a line saying the lesson counts by itself" do
      get("/course/hello")

      saving = page.css("#lesson-exercises form, #lesson-exercises input[type='submit']")
      expect(saving.reject { |node| node.ancestors("turbo-frame#course-feedback").any? }).to(be_empty)
      expect(page.at_css("#lesson-exercises").text).to(include(I18n.t("course.lesson_save_hint")))
    end
  end

  it "serves guests the same tabs with no pointer, no completion and no answers", :no_auth do
    get("/course/hello")

    expect(response.headers["Cache-Control"]).to(include("public"))
    expect(root["data-course-lesson-place-url-value"]).to(be_nil)
    expect(root["data-lesson-answers"]).to(be_nil)
    expect(root["data-lesson-store"]).to(eq("course-lesson:hello"))
    expect(page.css("[data-task-id]").map { |task| task["data-task-id"] }).to(eq(lesson.task_keys))
    expect(page.at_css("[data-course-lesson-target='done']")).to(be_present)
  end

  describe "the ends of the lesson" do
    it "offers the next lesson as one button with its title and minutes, its situation, and no previous line" do
      lessons = CourseTasksFixture::DATA["lessons"].map do |row|
        row["slug"] == "where-from" ? row.merge("checks" => CourseTasksFixture::CHECKS) : row
      end

      use_course_fixture(CourseTasksFixture::DATA.merge("lessons" => lessons))

      get("/course/hello")

      card = page.at_css("#lesson-exercises .bg-brand-soft")
      expect(card.at_css("a").text.squish).to(eq("Next: 2 · Where from · 5 min"))
      expect(card.text).to(include("A neighbour asks."))
      expect(card.css("a").map { |link| link["href"] }).to(
        all(end_with("/course/where-from")).and(have_attributes(size: 1))
      )
      expect(page.at_css("#lesson-text details")).to(be_nil)
    end

    it "opens the previous lesson's situation from a collapsed line and has no card on the last lesson" do
      get("/course/scooters")

      expect(page.at_css("#lesson-text details").text).to(include("A neighbour asks."))
      expect(page.at_css("#lesson-exercises .bg-brand-soft")).to(be_nil)
      expect(page.at_css("#lesson-exercises a[href$='/course/where-from']")).to(be_present)

      get("/course/where-from")
      details = page.at_css("#lesson-text details")
      expect(details.at_css("summary").text).to(include(I18n.t("course.previously")))
      expect(details.text).to(include("Your first evening in the flat."))
      expect(details["open"]).to(be_nil)
    end

    it "prepares the done line and the mistakes section hidden for the script" do
      get("/course/hello")

      expect(page.at_css("[data-course-lesson-target='done']").key?("hidden")).to(be(true))
      expect(page.at_css("[data-course-lesson-target='mistakes']").key?("hidden")).to(be(true))
      expect(page.css("[data-course-lesson-target='copies'] *")).to(be_empty)
      expect(root["data-course-lesson-done-text-value"]).to(
        eq(I18n.t("course.lesson_done", score: "%{score}", total: "%{total}"))
      )
      expect(page.at_css("[data-course-lesson-score]").key?("hidden")).to(be(true))
    end
  end

  describe "the line back to the lesson" do
    def mode = page.at_css("[data-controller='lesson-return']")&.[]("data-lesson-return-mode-value")

    it "is not shown on the lesson and is forgotten on the course and the home page" do
      get("/course/hello")
      expect(mode).to(eq("here"))
      get("/course")
      expect(mode).to(eq("forget"))
      get("/desk")
      expect(mode).to(eq("forget"))
    end

    it "waits hidden on every other page" do
      get("/grammar/ma")

      line = page.at_css("[data-controller='lesson-return']")
      expect(line.key?("hidden")).to(be(true))
      expect(mode).to(be_nil)
      expect(page.css("[data-controller='lesson-return']").size).to(eq(1))
    end
  end
end
