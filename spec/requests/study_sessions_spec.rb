# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Study sessions" do
  before do
    5.times do |n|
      create(
        :lexeme,
        :character,
        text: [0x4E00 + n].pack("U"),
        readings: {"pinyin" => "yī", "zhuyin" => "ㄧ"},
        meanings: {"en" => "one"},
        data: {"moe_index" => n + 1}
      )
    end
  end

  it "opens a cram session that activates fresh characters" do
    get("/study", params: {mode: "cram", size: 3})
    expect(response).to(have_http_status(:ok))
    expect(LexemeMemory.active.count).to(eq(3 * 4))
    expect(response.body).to(include("name=\"lexeme_id\""))
  end

  it "warns on the back of a card about words that are easily confused with it" do
    Lexeme.delete_all
    create(:lexeme, kind: :word, text: "可以", readings: {"pinyin" => "kěyǐ"}, meanings: {"en" => "can"})

    get("/study", params: {mode: "cram", size: 1})

    links = Nokogiri::HTML5(response.body).css("[data-swipe-card-target='back'] a[data-no-swipe]").pluck("href")
    expect(links).to(include(a_string_ending_with("/pairs/hui-neng-keyi")))
  end

  it "leaves the bottom tab bar off the study screen so the answer buttons stay free on a phone" do
    get("/study", params: {mode: "cram", size: 3})

    expect(Nokogiri::HTML5(response.body).at_css("nav.fixed.bottom-0")).to(be_nil)
  end

  it "grades the shown facet on review and advances the queue" do
    get("/study", params: {mode: "cram", size: 3})
    lexeme_input = response.body[/<input[^>]*name="lexeme_id"[^>]*>/]
    lexeme_id = lexeme_input[/value="(\d+)"/, 1]
    facet_input = response.body[/<input[^>]*name="facet"[^>]*>/]
    facet = facet_input[/value="(\w+)"/, 1]
    session_input = response.body[/<input[^>]*name="session_id"[^>]*>/]
    session_id = session_input[/value="([^"]+)"/, 1]

    post(
      "/study/review",
      params: {lexeme_id:, facet:, session_id:, rating: "good", elapsed_ms: 900},
      headers: {"Accept" => "text/vnd.turbo-stream.html"}
    )

    expect(response).to(have_http_status(:ok))
    memory = LexemeMemory.find_by(lexeme_id:, facet: LexemeMemory.facets[facet])
    expect(memory.reps).to(eq(1))
    expect(LexemeReview.where(lexeme_id:, facet: LexemeMemory.facets[facet]).count).to(eq(1))
    expect(response.body).to(include("study-progress"))
  end

  it "requeues a missed card within the session without counting it done" do
    get("/study", params: {mode: "cram", size: 2})
    lexeme_id = response.body[/<input[^>]*name="lexeme_id"[^>]*>/][/value="(\d+)"/, 1]
    facet = response.body[/<input[^>]*name="facet"[^>]*>/][/value="(\w+)"/, 1]
    session_id = response.body[/<input[^>]*name="session_id"[^>]*>/][/value="([^"]+)"/, 1]

    post(
      "/study/review",
      params: {lexeme_id:, facet:, session_id:, rating: "again"},
      headers: {"Accept" => "text/vnd.turbo-stream.html"}
    )

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("0 / "))
  end

  def easy_first_answers
    10.times do |index|
      word = create(:lexeme, kind: :word, text: "升級#{index}", data: {"tbcl_grade" => 1})
      memory = LexemeMemory.create!(lexeme: word, user: current_user, facet: :recognition, activated_at: 1.hour.ago)
      LexemeReview.create!(
        lexeme_memory: memory,
        lexeme: word,
        user: current_user,
        facet: :recognition,
        rating: Fsrs::Scheduler::RATINGS[index < 8 ? :easy : :good],
        reviewed_at: 1.hour.ago,
        state_before: LexemeMemory.states[:unseen]
      )
    end
  end

  it "tells the learner once that their easy answers moved them up a level" do
    use_starter_fixture
    Learn::Starter.new(current_user).skip!
    easy_first_answers

    get("/study", params: {mode: "today"})

    expect(response.body).to(include(I18n.t("study.level_up.placement"), "href=\"#{placement_path}\""))
    expect(current_user.reload.level).to(eq("1"))

    get("/study", params: {mode: "today"})

    expect(response.body).not_to(include(I18n.t("study.level_up.placement")))
  end

  it "points a beginner with the pre-course still ahead to skipping it, once, instead of moving them up" do
    use_starter_fixture
    current_user.update!(prefs: current_user.prefs.merge("goal" => "guided", "start_level" => "zero"))
    easy_first_answers

    get("/study", params: {mode: "today"})

    expect(response.body).to(include(I18n.t("study.skip_hint.skip"), "href=\"#{desk_path(anchor: "precourse")}\""))
    expect(response.body).to(include("href=\"#{placement_path}\""))
    expect(current_user.reload.level_grade).to(eq(0))

    get("/study", params: {mode: "today"})

    expect(response.body).not_to(include(I18n.t("study.skip_hint.skip")))
  end
end
