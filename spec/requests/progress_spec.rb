# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The progress section" do
  it "carries the summary, the history and the collected data under one address" do
    [progress_path, progress_history_path, progress_data_path].each do |path|
      get(path)

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(I18n.t("progress.title")))
    end
  end

  it "reaches every tab from every tab" do
    get(progress_path)

    [progress_history_path, progress_data_path].each do |path|
      expect(response.body).to(include("href=\"#{path}\""))
    end
  end

  it "keeps the data tab under the language prefix like its siblings" do
    read_in("ru")
    get(progress_path(locale: :ru))

    expect(response.body).to(include("href=\"/ru/progress/data\""))

    raw_get("/progress/data")

    expect(response).to(redirect_to(%r{/(en|ru)/progress/data\z}))
  end

  it "shows what a learner can act on next to the day streak" do
    get(progress_path)

    expect(response.body).to(
      include(
        I18n.t("stats.coverage_tocfl"),
        I18n.t("stats.skills"),
        I18n.t("stats.forecast"),
        I18n.t("stats.streak"),
        I18n.t("stats.streak_none")
      )
    )
  end

  it "keeps a resting streak and marks the rest day on the activity map" do
    user = @authenticated_user
    word = create(:lexeme, kind: :word, text: "休息")
    memory = LexemeMemory.create!(user:, lexeme: word, facet: :recognition, state: :review, due_at: 1.day.from_now)
    today = Time.zone.today
    (2..31).each do |offset|
      day = today - offset
      LexemeReview.create!(
        user:,
        lexeme: word,
        lexeme_memory: memory,
        facet: :recognition,
        rating: Fsrs::Scheduler::RATINGS.fetch(:good),
        reviewed_at: day.in_time_zone.noon,
        reviewed_on: day
      )
    end

    rest = I18n.l(today - 1, format: :short)

    get(progress_path)

    expect(response.body).to(
      include(
        I18n.t("stats.streak_resting", date: I18n.l(today - 31, format: :short)),
        I18n.t("stats.streak_rest_left", count: 1),
        I18n.t("stats.streak_rests", count: 1, date: rest),
        "title=\"#{I18n.t("stats.activity_rest", date: rest)}\"",
        ProgressHelper::REST_MARK
      )
    )
  end

  it "counts what is stored about the user on the data tab" do
    lexeme = create(:lexeme, kind: :character, text: "水", meanings: {"en" => "water"})
    Lexemes::Activator.new.call(lexeme)

    get(progress_data_path)

    expect(response.body).to(include(I18n.t("auth.data_rows.memories")))
    expect(response.body).to(include(I18n.t("auth.data_excluded")))
  end

  it "no longer answers on the addresses it replaced" do
    %w[/stats /history].each do |path|
      get(path)

      expect(response).to(have_http_status(:not_found))
    end
  end

  it "offers one menu entry instead of two" do
    get(desk_path)

    expect(response.body).to(include(I18n.t("nav.menu.items.progress")))
    expect(response.body).to(include("href=\"#{progress_path}\""))
  end

  it "closes with this week's mistakes and a session to redrill them" do
    user = @authenticated_user
    word = create(:lexeme, kind: :word, text: "錯字")
    memory = LexemeMemory.create!(user:, lexeme: word, facet: :recognition, state: :review, due_at: 1.day.from_now)
    LexemeReview.create!(
      user:,
      lexeme: word,
      lexeme_memory: memory,
      facet: :recognition,
      rating: Fsrs::Scheduler::RATINGS.fetch(:again),
      reviewed_at: 1.hour.ago
    )

    get(progress_path)

    expect(response.body).to(include("id=\"mistakes\"", "錯字", "/study?mode=mistakes", "Redrill 1 word"))
  end

  it "sends the old mistake notebook address to the progress page" do
    get("/mistakes")

    expect(response).to(redirect_to("/en/progress#mistakes"))
  end
end
