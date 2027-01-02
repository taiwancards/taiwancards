# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Desks" do
  it "sends a returning person straight to their language desk" do
    user = create(:user, google_uid: "desk-uid")
    sign_in(user)

    expect(response).to(redirect_to("/en/desk"))
  end

  it "renders the Taiwanese home screen laid out for the learner's goal" do
    get("/desk")
    page = response.parsed_body

    expect(response).to(have_http_status(:ok))
    expect(page.at_css("title").text).to(include(I18n.t("languages.zh-TW")))
    expect(response.body).to(include(I18n.t("goals.options.guided.short")))
    expect(page.at_css("#desk-start")).to(be_present)
  end

  it "renders in the language the address asks for", :past_first_steps do
    sign_in(create(:user, locale: "ru"))

    raw_get("/desk")
    expect(response).to(redirect_to("/ru/desk"))
    follow_redirect!
    expect(response.body).to(include("В колоде"))
  end

  it "says how many chosen words were marked as known, in every language" do
    sign_in(create(:user))
    lexeme = create(:lexeme)

    Locales::ALL.each do |locale|
      post("/#{locale}/desks/known", params: {lexeme_ids: [lexeme.id]})

      expect(flash[:notice]).to(eq(I18n.t("textbook.marked_known", count: 1, locale:, raise: true)), locale)
    end
  end

  def tocfl_level
    collection = Collection.create!(kind: :tocfl, name: "TOCFL Novice 1", level_tag: "Novice1", position: 0)
    collection.add_lexeme(create(:lexeme, kind: :word, text: "你"))
    Collection.reset_counters(collection.id, :collection_items)
    collection
  end

  it "shows an exam candidate the countdown, readiness by level and the exam papers" do
    collection = tocfl_level
    user = sign_in(create(:user, prefs: {"goal" => "tocfl"}))
    StudyPlan.create!(user:, target_level: "Novice1", target_date: 30.days.from_now.to_date)

    get("/desk")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("Readiness by TOCFL level", "30 days to the exam"))
    expect(response.body).to(include("/tocfl/#{collection.id}", "Open the exam hall", "/grammar?level=1"))
  end

  it "asks an exam candidate without a plan for the level and date", :past_first_steps do
    tocfl_level
    sign_in(create(:user, prefs: {"goal" => "tocfl"}))

    get("/desk")

    expect(response.body).to(include("No exam date yet", "/plan/new"))
  end

  it "shows a class-goer their decks and sends the main button to them" do
    user = sign_in(create(:user, prefs: {"goal" => "classes"}))
    desk = Collection.create!(kind: :manual, name: "Lesson 3", user:)
    desk.add_lexeme(create(:lexeme, kind: :word, text: "課本"))

    get("/desk")

    expect(response.body).to(include("Lesson 3", "/study?mode=decks", "/desks/new?tab=import"))
    expect(response.body).not_to(include("Readiness by TOCFL level"))
  end

  it "points a class-goer without decks at making the first one", :past_first_steps do
    sign_in(create(:user, prefs: {"goal" => "classes"}))

    get("/desk")

    expect(response.body).to(include("Start with a deck for your class", "href=\"/en/desks/new\""))
  end

  it "shows a guided learner the next step and the course by stage", :past_first_steps do
    tocfl_level
    sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "experienced", "level" => "3"}))

    get("/desk")

    expect(response.body).to(include("Course by stage", "Your level", "/course"))
    expect(response.body).not_to(include("Readiness by TOCFL level"))
  end

  it "points a guided learner above B1 past the course to graded reading", :past_first_steps do
    sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "experienced", "level" => "6"}))

    get("/desk")

    expect(response.body).to(include(I18n.t("desk.guided.beyond_course_title"), "/en/graded"))
    expect(response.body).not_to(include(I18n.t("desk.guided.lesson_open")))
  end

  it "invites everyone whose profile is not set up to finish it, whichever way they came in", :past_first_steps do
    [
      create(:user, :undecided),
      create(:user, prefs: {"goal" => "tocfl", "language_chosen" => true}),
      create(:user, prefs: {"entry_door" => "text", "language_chosen" => true})
    ].each do |user|
      sign_in(user)
      get("/en/desk")

      card = response.parsed_body.at_css("#setup-offer")
      expect(card).to(be_present)
      expect(card.text).to(include(I18n.t("doors.setup.title"), I18n.t("doors.setup.body")))
      expect(card.css("a").pluck("href")).to(eq(%w[/en/start]))
    end
  end

  def memory!(user, word, facet, due_at:, state: :review)
    LexemeMemory.create!(user:, lexeme: word, facet:, state:, due_at:, activated_at: 2.days.ago)
  end

  def tiles
    block = response.parsed_body.at_css("#desk-start").ancestors("section").first
    block.css(".text-3xl").to_h { |node| [node.next_element.text, node.text] }
  end

  it "counts due cards, not words, and new words still allowed today on the tiles" do
    user = sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "experienced", "level" => "3"}))
    word = create(:lexeme, kind: :word, text: "到期")
    other = create(:lexeme, kind: :word, text: "明天")
    memory!(user, word, :recognition, due_at: 1.hour.ago)
    memory!(user, word, :listening, due_at: 1.hour.ago)
    memory!(user, other, :recognition, due_at: 1.day.from_now)
    memory!(user, other, :reading, due_at: 1.hour.ago, state: :unseen)
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(7))

    get("/en/desk")

    expect(tiles).to(include(I18n.t("desk.due") => "2", I18n.t("desk.unseen") => "7"))
    expect(response.parsed_body.css("#desk-start span").map(&:text)).to(
      eq([I18n.t("desk.start"), I18n.t("desk.start_hint")])
    )
  end

  it "shows an exam candidate the daily allowance of new words" do
    tocfl_level
    user = sign_in(create(:user, prefs: {"goal" => "tocfl", "level" => "1", "study" => {"daily_new_limit" => 12}}))
    StudyPlan.create!(user:, target_level: "Novice1", target_date: 30.days.from_now.to_date)

    get("/en/desk")

    expect(response.body).to(include(I18n.t("desk.exam.quota", count: Study::DailyLoad.new(user).quota)))
    expect(Study::DailyLoad.new(user).quota).to(be >= 12)
    expect(response.body).to(include("words a day"))
  end

  it "drops the card once the goal and the starting point are known" do
    sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "zero", "language_chosen" => true}))

    get("/en/desk")

    expect(response.body).not_to(include("id=\"setup-offer\""))
  end

  it "counts only a day's share of the placement checks the learner never answered" do
    user = sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "experienced", "level" => "3"}))
    12.times do |index|
      word = create(:lexeme, kind: :word, text: "查#{index}", data: {"tbcl_grade" => 3})
      LexemeMemory.create!(
        user:,
        lexeme: word,
        facet: :recognition,
        state: :review,
        reps: 1,
        lapses: 0,
        difficulty: 5.0,
        stability: 45,
        activated_at: 60.days.ago,
        due_at: 20.days.ago
      )
    end

    get("/en/desk")

    expect(tiles).to(include(I18n.t("desk.due") => Placement::Seeder::UPKEEP_PER_DAY.to_s))
  end

  it "offers to continue a placement test left halfway" do
    user = sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "zero", "language_chosen" => true}))
    PlacementTest.create!(
      user:,
      status: :in_progress,
      intake: {
        "answers" => {"experience" => "some", "script" => "pinyin", "characters" => "few", "variety" => "taiwan"}
      },
      asked: [{"id" => "a", "axis" => "lexis", "grade" => 1, "correct" => true}],
      pending: {"id" => "b", "axis" => "lexis", "grade" => 1}
    )

    get("/en/desk")

    row = response.parsed_body.at_css("#placement-resume")
    expect(row["href"]).to(eq("/en/placement"))
    expect(row.text).to(
      include(I18n.t("desk.placement_resume"), I18n.t("placement.progress", n: 2, total: Placement::Plan::STAGE_ONE))
    )

    PlacementTest.update_all(status: PlacementTest.statuses[:finished])
    get("/en/desk")
    expect(response.body).not_to(include("placement-resume"))
  end

  %w[guided tocfl].each do |goal|
    it "says that nothing is due when both tiles are zero for the goal #{goal}", :past_first_steps do
      sign_in(create(:user, prefs: {"goal" => goal, "start_level" => "experienced", "level" => "3"}))
      allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(0))

      get("/en/desk")

      expect(tiles).to(include(I18n.t("desk.due") => "0", I18n.t("desk.unseen") => "0"))
      expect(response.parsed_body.css("#desk-start span").map(&:text)).to(
        eq([I18n.t("desk.start"), I18n.t("desk.start_hint_more")])
      )
    end
  end
end
