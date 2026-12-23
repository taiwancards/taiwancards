# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Placement test" do
  READER = {experience: "year", script: "zhuyin", characters: "read", variety: "taiwan"}.freeze
  NEWCOMER = {experience: "none", script: "none", characters: "none", variety: "none"}.freeze

  SAMPLES = {
    "lexis" => {
      "prompt" => "學校",
      "hint" => "ㄒㄩㄝˊ ㄒㄧㄠˋ",
      "choices" => %w[school river money tea],
      "choice_lang" => "en"
    },
    "characters" => {"prompt" => "學", "choices" => %w[study river money tea], "choice_lang" => "en"},
    "listening" => {
      "audio" => {"url" => "/audio/word.opus", "stop_ms" => 0},
      "choices" => %w[school river money tea],
      "choice_lang" => "en"
    },
    "listening_sentences" => {
      "audio" => {"url" => "/audio/line.mp3"},
      "choices" => ["I am home.", "It rains.", "See you.", "Thanks."],
      "choice_lang" => "en"
    },
    "sentences" => {
      "prompt" => "我今天在家。",
      "choices" => ["I am home today.", "It rains.", "See you.", "Thanks."],
      "choice_lang" => "en"
    },
    "grammar" => {"prompt" => "你是安安＿＿？", "hint" => "Are you An-an?", "choices" => %w[嗎 呢 很 也]},
    "replies" => {
      "context" => [{"who" => "An-an", "zh" => "你要喝什麼？"}],
      "choices" => %w[我要喝茶。 我是學生。 不會！ 再見！]
    },
    "tones" => {"audio" => {"url" => "/audio/ma2.mp3"}, "choices" => %w[1 2 3 4]},
    "syllables" => {"audio" => {"url" => "/audio/ba4.mp3"}, "choices" => %w[ㄅㄚˋ ㄅㄚ ㄆㄚˋ ㄇㄚˋ]},
    "script" => {"prompt" => "ㄇㄚˇ", "choices" => %w[馬 媽 罵 麻]},
    "taiwan" => {"prompt" => "taxi", "choices" => %w[計程車 出租車], "guess" => 0.5},
    "traditional" => {"prompt" => "学", "choices" => %w[學 灣 麼 醫]}
  }.freeze

  def sample_item(axis, grade, serial)
    {
      "id" => "#{axis}-#{serial}",
      "axis" => axis,
      "grade" => grade.clamp(Placement::Plan.grades_for(axis)),
      "guess" => 0.25,
      "answer" => 0,
      "choice_lang" => "zh-TW"
    }.merge(SAMPLES.fetch(axis))
  end

  def fake_bank
    serial = 0
    bank = double("bank")
    allow(bank).to(receive(:item_for)) { |axis:, grade:, **| sample_item(axis, grade, serial += 1) }
    allow(Placement::ItemBank).to(receive(:new).and_return(bank))
  end

  def current_test = PlacementTest.where(user: @authenticated_user).order(:created_at, :id).last

  def start(intake = READER) = post("/placement", params: {intake:})

  def reply(choice: 0, item: current_test.pending["id"]) = post("/placement/answer", params: {item:, choice:})

  def answer_until(status, test = -> { current_test })
    Placement::Plan::MAX_TOTAL.times do
      break unless test.call.asking?

      post("/placement/answer", params: {item: test.call.pending["id"], choice: test.call.pending["answer"]})
    end

    expect(test.call.status).to(eq(status))
  end

  def finish_quick(intake = READER)
    start(intake)
    answer_until("estimated")
    post("/placement/answer", params: {decision: "keep"})
  end

  def finish_full(intake = READER)
    start(intake)
    answer_until("estimated")
    post("/placement/answer", params: {decision: "refine"})
    answer_until("finished")
  end

  describe "the intake" do
    it "asks all four questions without choosing an answer for the learner" do
      get("/placement")

      expect(response.body).to(include(I18n.t("placement.intake.experience.question")))
      radios = response.body.scan(/<input[^>]*type="radio"[^>]*>/)
      expect(radios.length).to(eq(Placement::Intake::QUESTIONS.values.sum(&:length)))
      expect(radios).to(all(include("required")))
      expect(radios.grep(/checked/)).to(be_empty)
      expect(response.body).not_to(include("name=\"short\""))
    end

    it "refuses to start until every question is answered" do
      start(READER.except(:variety))

      expect(current_test).to(be_nil)
      expect(flash[:alert]).to(eq(I18n.t("placement.intake.incomplete")))
    end
  end

  describe "with the real item bank" do
    before do
      12.times do |i|
        create(
          :lexeme,
          kind: :word,
          text: "詞彙#{i}",
          meanings: {"en" => "meaning #{i}"},
          data: {"tocfl_level" => "Novice2", "freq_rank" => i + 1, "pos" => "N"}
        )
      end

      allow(Huayu::MoeAudio).to(
        receive(:for).and_return(
          Huayu::MoeAudio::Clip.new(scope: "words", id: "ABCD12", head_ms: 0, zhuyin: nil, pinyin: nil)
        )
      )
    end

    it "serves a word, then a recording, each carrying its own identity" do
      start

      first = current_test.pending
      get("/placement")
      expect(response.body).to(include(first["prompt"], first["id"], I18n.t("placement.ask.lexis")))

      reply(choice: (first["answer"] + 1) % first["choices"].length)
      second = current_test.reload.pending

      expect(first["axis"]).to(eq("lexis"))
      expect(second["axis"]).to(eq("listening"))
      expect(second["id"]).not_to(eq(first["id"]))
      expect(current_test.asked.first).to(include("id" => first["id"], "correct" => false, "stage" => 1))
    end
  end

  describe "answering" do
    before { fake_bank }

    it "ignores an answer meant for another question and shows the current one again" do
      start
      pending = current_test.pending

      reply(item: "lexis-elsewhere")

      expect(current_test.reload.asked).to(be_empty)
      expect(current_test.pending).to(eq(pending))
      expect(response).to(redirect_to(placement_path))
    end

    it "counts a double click once" do
      start
      item = current_test.pending["id"]

      reply(item:)
      reply(item:)

      expect(current_test.reload.asked.length).to(eq(1))
    end

    it "records “I don't know” as wrong, without any credit for guessing" do
      start

      reply(choice: PlacementTest::UNKNOWN)

      expect(current_test.reload.asked.first).to(include("correct" => false, "unknown" => true, "guess" => 0.0))
    end

    it "treats a missing choice as wrong rather than crashing" do
      start
      reply(choice: "")

      expect(current_test.reload.asked.first["correct"]).to(be(false))
    end

    it "never asks the same question twice" do
      finish_full

      ids = current_test.asked.map { |row| row["id"] }
      expect(ids.uniq.length).to(eq(ids.length))
    end
  end

  describe "the two stages" do
    before { fake_bank }

    it "offers a provisional level after the quick round with a choice to refine or keep it" do
      start
      answer_until("estimated")

      get("/placement")

      expect(current_test.answered_count).to(eq(Placement::Plan::STAGE_ONE))
      expect(response.body).to(include(I18n.t("placement.estimate.refine"), I18n.t("placement.estimate.keep")))
    end

    it "keeps the quick estimate as the result when the learner stops there" do
      finish_quick

      expect(current_test).to(be_status_finished)
      expect(current_test).not_to(be_refined)
      get("/placement")
      expect(response.body).to(include(I18n.t("placement.apply_partial")))
      expect(response.body).to(include(I18n.t("placement.apply_level")))
      expect(response.body).not_to(include(I18n.t("placement.apply")))
    end

    it "refines with more questions and a per-skill profile, showing progress against an estimate" do
      start
      answer_until("estimated")
      post("/placement/answer", params: {decision: "refine"})

      get("/placement")
      expect(response.body).to(match(/#{Placement::Plan::STAGE_ONE + 1}\D+\d+/))
      answer_until("finished")

      expect(current_test).to(be_refined)
      expect(current_test.answered_count).to(be_between(Placement::Plan::STAGE_ONE + 1, Placement::Plan::MAX_TOTAL))
      expect(current_test.skills.keys).to(include("listening", "reading", "characters", "grammar"))
    end

    it "ignores a decision while questions are still being asked" do
      start
      post("/placement/answer", params: {decision: "keep"})

      expect(current_test.reload).to(be_status_in_progress)
    end

    it "answers a newcomer with no experience and no characters at once, offering the test anyway" do
      start(NEWCOMER)

      expect(current_test).to(be_status_finished)
      expect(current_test.result_grade).to(eq(0))
      expect(current_test.asked).to(be_blank)
      get("/placement")
      expect(Nokogiri::HTML(response.body).text).to(
        include(I18n.t("placement.result_zero"), I18n.t("placement.from_zero"), I18n.t("placement.take_anyway"))
      )

      post("/placement", params: {intake: NEWCOMER, anyway: 1})
      expect(current_test).to(be_asking)
    end

    it "sends a learner at chance on the easiest questions straight to a complete-beginner result" do
      post("/placement", params: {intake: NEWCOMER, anyway: 1})
      Placement::Plan::STAGE_ONE.times { reply(choice: PlacementTest::UNKNOWN) }

      expect(current_test.reload).to(be_status_finished)
      expect(current_test.result_grade).to(eq(0))
      get("/placement")
      expect(response.body).to(include(I18n.t("placement.result_zero"), I18n.t("placement.next.starter.link")))
    end

    it "asks a learner who reads no characters nothing about reading" do
      finish_full(NEWCOMER.merge(experience: "some", script: "pinyin"))

      axes = current_test.asked.map { |row| row["axis"] }.uniq
      expect(axes).to(include("listening", "listening_sentences"))
      expect(axes).not_to(include("lexis", "characters", "sentences", "grammar", "replies"))
    end
  end

  describe "applying the result" do
    before do
      fake_bank
      allow(Huayu::MoeAudio).to(
        receive(:for).and_return(
          Huayu::MoeAudio::Clip.new(scope: "words", id: "ABCD12", head_ms: 0, zhuyin: nil, pinyin: nil)
        )
      )
      (1..4).each do |grade|
        create(
          :lexeme,
          kind: :word,
          text: "級#{grade}詞",
          meanings: {"en" => "w#{grade}"},
          data: {"tocfl_level" => SentenceProfile::TOCFL_LEVELS.fetch(grade - 1), "freq_rank" => grade}
        )
      end
    end

    def memories = LexemeMemory.owned_by(@authenticated_user)

    it "sets the level but marks nothing as known after the quick round only" do
      finish_quick

      post("/placement/apply", params: {grade: 3})

      expect(current_test.reload).to(be_status_applied)
      expect(@authenticated_user.reload.level).to(eq("3"))
      expect(memories).to(be_empty)
      expect(flash[:notice]).to(eq(I18n.t("placement.applied_level")))
    end

    it "suggests the cautious level and seeds reading and listening up to their own grades" do
      finish_full
      current_test.update!(
        profile: current_test.profile.merge("suggested" => 3, "sides" => {"reading" => 1, "listening" => 3})
      )

      get("/placement")
      expect(response.body).to(match(/<option selected="selected" value="3">/))
      post("/placement/apply")

      facets = memories.joins(:lexeme).pluck("lexemes.text", :facet).group_by(&:first).transform_values { |rows|
        rows.map(&:last).sort
      }
      expect(facets["級1詞"]).to(eq(%w[listening reading recognition]))
      expect(facets["級3詞"]).to(eq(%w[listening]))
      expect(facets).not_to(have_key("級4詞"))
      expect(@authenticated_user.reload.level).to(eq("3"))
    end

    it "shifts both sides when the learner picks another level" do
      finish_full
      current_test.update!(
        profile: current_test.profile.merge("suggested" => 3, "sides" => {"reading" => 2, "listening" => 2})
      )

      post("/placement/apply", params: {grade: 4})

      expect(memories.joins(:lexeme).where(lexemes: {text: "級3詞"}).pluck(:facet)).to(
        contain_exactly("recognition", "reading", "listening")
      )
    end

    it "applies a complete beginner as a beginner and clears earlier untouched seeds" do
      Placement::Seeder.new(@authenticated_user).call(2)
      finish_full

      post("/placement/apply", params: {grade: 0})

      expect(@authenticated_user.reload.level).to(eq("zero"))
      expect(memories).to(be_empty)
    end

    it "does not seed twice when applied again" do
      finish_full
      post("/placement/apply", params: {grade: 2})
      seeded = memories.count

      current_test.update!(status: :finished)
      post("/placement/apply", params: {grade: 2})

      expect(memories.count).to(eq(seeded))
    end
  end

  describe "history" do
    before { fake_bank }

    it "keeps a finished test when another one starts, and replaces only an unfinished one" do
      finish_quick
      finished = current_test

      start
      unfinished = current_test
      start

      expect(PlacementTest.exists?(finished.id)).to(be(true))
      expect(PlacementTest.exists?(unfinished.id)).to(be(false))
      expect(current_test).to(be_status_in_progress)
    end

    it "offers the intake again from a finished result" do
      finish_quick

      get("/placement", params: {retake: 1})

      expect(response.body).to(include(I18n.t("placement.intake.experience.question")))
    end
  end

  describe "every question and result in every language" do
    around do |example|
      previous = ActionView::Helpers::TranslationHelper.raise_on_missing_translations
      ActionView::Helpers::TranslationHelper.raise_on_missing_translations = true
      example.run
    ensure
      ActionView::Helpers::TranslationHelper.raise_on_missing_translations = previous
    end

    let(:intake) { {"answers" => READER.transform_keys(&:to_s).merge("variety" => "china")} }

    it "labels and explains every kind of question" do
      test = PlacementTest.create!(user: @authenticated_user, status: :refining, intake:)

      Locales::ALL.each do |code|
        @authenticated_user.update!(locale: code)
        in_locale(code) do
          SAMPLES.each_key do |axis|
            test.update!(pending: sample_item(axis, 3, 1), asked: [])
            get("/placement")

            expect(response).to(have_http_status(:ok))
            expect(response.body).to(
              include(
                *%W[axes.#{axis} ask.#{axis} unknown].map { |key| ERB::Util.html_escape(I18n.t("placement.#{key}")) }
              )
            )
          end
        end
      end
    end

    it "renders the provisional and final results with the profile and next steps" do
      skills = {
        "listening" => {"grade" => 2, "count" => 6},
        "reading" => {"grade" => 5, "count" => 8},
        "characters" => {"grade" => 0, "count" => 4},
        "grammar" => {"grade" => 3, "count" => 6}
      }
      profile = {
        "stage" => 2,
        "grade" => 4,
        "position" => 0.5,
        "suggested" => 3,
        "skills" => skills,
        "diagnostics" => {"script" => 1.0, "traditional" => 0.0}
      }
      test = PlacementTest.create!(user: @authenticated_user, status: :estimated, intake:, profile:)

      Locales::ALL.each do |code|
        @authenticated_user.update!(locale: code)
        in_locale(code) do
          test.update!(status: :estimated, result_grade: nil)
          get("/placement")
          expect(response.body).to(include(I18n.t("placement.estimate.title")))

          test.update!(status: :finished, result_grade: 4)
          get("/placement")
          shown = %w[skills.characters band_zero next_title next.ear.link next.characters.link next.grammar.link]
          expect(response.body).to(include(*shown.map { |key| ERB::Util.html_escape(I18n.t("placement.#{key}")) }))
        end
      end
    end
  end

  it "warns a China-variant learner that nothing here is simplified" do
    fake_bank
    start(READER.merge(variety: "china"))
    current_test.update!(status: :finished, result_grade: 2, pending: {}, profile: {"position" => 0.0})

    get("/placement")

    expect(response.body).to(include(I18n.t("placement.china.title")))
  end

  context("for a visitor with no account", :no_auth) do
    before { fake_bank }

    def guest_test = PlacementTest.guest.order(:created_at, :id).last

    def finish_as_guest
      start
      answer_until("estimated", -> { guest_test })
      post("/placement/answer", params: {decision: "keep"})
    end

    it "runs the whole test without an account and sees the same result" do
      finish_as_guest

      expect(guest_test).to(be_status_finished)
      get("/placement")
      expect(response.body).to(include(I18n.t("placement.guest.title"), I18n.t("placement.result_title")))
      expect(response.body).not_to(include(I18n.t("placement.apply")))
    end

    it "keeps one visitor's test away from another visitor" do
      start
      reset!

      get("/placement")

      expect(response.body).to(include(I18n.t("placement.intake.experience.question")))
    end

    it "hands the finished test to the account the visitor signs in with, and returns to it" do
      finish_as_guest
      get("/placement")
      user = create(:user)
      OmniAuth.config.test_mode = true
      OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
        provider: "google_oauth2",
        uid: "test-uid-#{user.id}",
        info: {email: user.email, name: user.name},
        credentials: {token: "access-token", refresh_token: "refresh-token", expires_at: 2.hours.from_now.to_i}
      )

      get("/auth/google_oauth2/callback")

      expect(response).to(redirect_to(placement_path))
      expect(PlacementTest.where(user:).sole).to(be_status_finished)
      expect(PlacementTest.guest).to(be_empty)
    end

    it "clears out tests that visitors abandoned a day ago" do
      stale = PlacementTest.create!(status: :in_progress, intake: {}, updated_at: 2.days.ago)

      start

      expect(PlacementTest.exists?(stale.id)).to(be(false))
      expect(guest_test).to(be_present)
    end

    it "still asks for an account before marking anything as known" do
      post("/placement/apply", params: {grade: 2})

      expect(response).to(redirect_to(login_path))
    end
  end
end
