# frozen_string_literal: true

require "rails_helper"

RSpec.describe "A study run" do
  def card
    body = response.body
    {
      lexeme_id: body[/<input[^>]*name="lexeme_id"[^>]*>/]&.[](/value="(\d+)"/, 1),
      facet: body[/<input[^>]*name="facet"[^>]*>/]&.[](/value="(\w+)"/, 1),
      session_id: body[/<input[^>]*name="session_id"[^>]*>/]&.[](/value="([^"]+)"/, 1)
    }
  end

  def answer(rating)
    post(
      "/study/review",
      params: card.merge(rating: rating, elapsed_ms: 800),
      headers: {"Accept" => "text/vnd.turbo-stream.html"}
    )
  end

  def big_desk(size)
    desk = Collection.create!(kind: :manual, name: "Everything", user: @authenticated_user)
    size.times { |n| desk.add_lexeme(create(:lexeme, kind: :word, text: "詞彙#{n}", meanings: {"en" => "x"})) }
    desk
  end

  it "runs a whole desk without stuffing the queue into the session cookie" do
    desk = big_desk(120)

    get("/study", params: {mode: "collection", collection_id: desk.id})

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("240"))
  end

  it "keeps dealing fresh cards and never repeats one that was passed" do
    desk = big_desk(40)
    get("/study", params: {mode: "collection", collection_id: desk.id})

    seen = []
    20.times do
      seen << card.values_at(:lexeme_id, :facet)
      answer("good")
      expect(response).to(have_http_status(:ok))
    end

    expect(seen.uniq.size).to(eq(20))
  end

  it "brings a missed card back and counts it as still remaining" do
    desk = big_desk(2)
    get("/study", params: {mode: "collection", collection_id: desk.id})
    counter = %r{\d+ / (\d+) done}
    untouched = response.body[counter]
    total = untouched[counter, 1].to_i
    missed = card.values_at(:lexeme_id, :facet)

    answer("again")
    expect(response.body).to(include(untouched))

    (total - 1).times { answer("good") }
    expect(card.values_at(:lexeme_id, :facet)).to(eq(missed))
  end

  it "rebuilds the same queue after the page is reloaded mid-run" do
    desk = big_desk(3)
    get("/study", params: {mode: "collection", collection_id: desk.id})
    answer("good")
    following = card

    get("/study", params: {mode: "collection", collection_id: desk.id})

    expect(response).to(have_http_status(:ok))
    expect(card[:session_id]).not_to(eq(following[:session_id]))
  end

  it "offers the next sitting of the same desk once a sitting is through, and nothing when the desk is" do
    desk = big_desk(1)
    get("/study", params: {mode: "desk", collection_id: desk.id})

    Study::Run.resume(session[:study]).total.times { answer("easy") }

    expect(response.body).to(include(I18n.t("study.next_sitting")))
    expect(response.body).to(include("collection_id=#{desk.id}"))

    get("/study", params: {mode: "desk", collection_id: desk.id})

    expect(response.body).to(include(I18n.t("study.done_title")))
    expect(response.body).not_to(include(I18n.t("study.next_sitting")))
  end

  it "caps a daily sitting at the cards-per-sitting setting" do
    big_desk(Study::Preferences.for(@authenticated_user).session_size + 5).lexemes.each do |lexeme|
      LexemeMemory.create!(
        lexeme:,
        user: @authenticated_user,
        facet: :recognition,
        state: :review,
        stability: 3,
        due_at: 1.day.ago,
        last_reviewed_at: 4.days.ago,
        activated_at: 5.days.ago
      )
    end

    get("/study", params: {mode: "daily"})

    expect(Study::Run.resume(session[:study]).total).to(eq(Study::Preferences.for(@authenticated_user).session_size))
  end

  context("with a daily allowance of new words") do
    def allow_new(count)
      @authenticated_user.write_prefs("study" => {"daily_new_limit" => count, "learn_ahead_minutes" => 0})
      @authenticated_user.save!
    end

    def finish_sitting
      Study::Run.resume(session[:study]).total.times { answer("good") }
    end

    def continue_anyway_href
      response.body[/<a[^>]*href="([^"]*)"[^>]*>#{I18n.t("study.continue_anyway")}</, 1]&.gsub("&amp;", "&")
    end

    def quota_title = ERB::Util.html_escape(I18n.t("study.quota_title"))

    before { Array.new(3) { |n| create(:lexeme, kind: :word, text: "新詞#{n}", meanings: {"en" => "x"}) } }

    it "offers the next sitting and nothing more while the allowance lasts" do
      allow_new(10)
      get("/study", params: {mode: "daily"})
      finish_sitting

      expect(response.body).to(include(I18n.t("study.done_title"), I18n.t("study.next_sitting")))
      expect(continue_anyway_href).to(be_nil)
    end

    it "shows the plain finished screen to a learner who takes nothing new" do
      allow_new(0)
      get("/study", params: {mode: "daily"})

      expect(response.body).to(include(I18n.t("study.done_title")))
      expect(response.body).not_to(include(quota_title))
      expect(continue_anyway_href).to(be_nil)
    end

    it "says the allowance is reached and lets the learner continue anyway when nothing else is left" do
      allow_new(1)
      get("/study", params: {mode: "daily"})
      finish_sitting

      expect(response.body).to(include(I18n.t("study.next_sitting"), quota_title))
      expect(response.body).not_to(include("x over"))
      expect(continue_anyway_href).to(include("beyond_limit=1"))

      get("/study", params: {mode: "daily"})

      expect(Study::Run.resume(session[:study]).total).to(eq(0))
      expect(response.body).to(include(quota_title))
      expect(response.body).not_to(include(I18n.t("study.next_sitting")))

      get(continue_anyway_href)

      expect(Study::Run.resume(session[:study]).total).to(eq(2))
      expect(card[:facet]).to(eq("recognition"))
    end
  end

  it "shows the finished screen instead of failing when the session is gone" do
    post("/study/review", params: {lexeme_id: "1", facet: "recognition", rating: "good"})

    expect(response).to(redirect_to(study_path(mode: "daily")))
  end

  it "survives a collection run with no collection behind it" do
    get("/study", params: {mode: "collection"})

    expect(response).to(have_http_status(:ok))
  end

  it "grades a listening card" do
    lexeme = create(:lexeme, kind: :word, text: "聽力", meanings: {"en" => "x"})
    memory = LexemeMemory.create!(lexeme:, user: @authenticated_user, facet: :listening, activated_at: Time.current)

    expect { Lexemes::ReviewProcessor.new.call(memory, rating: "good") }
      .to(change(LexemeReview, :count).by(1))
  end
end
