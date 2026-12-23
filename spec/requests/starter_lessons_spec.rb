# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Starter lessons" do
  let(:user) { sign_in(create(:user, prefs: {"goal" => "guided", "start_level" => "zero"})) }

  let!(:words) do
    {
      "你" => create(
        :lexeme,
        kind: :character,
        text: "你",
        readings: {"pinyin" => "nǐ", "zhuyin" => "ㄋㄧˇ"},
        meanings: {"en" => "you"}
      ),
      "好" => create(
        :lexeme,
        kind: :character,
        text: "好",
        readings: {"pinyin" => "hǎo", "zhuyin" => "ㄏㄠˇ"},
        meanings: {"en" => "good"}
      ),
      "你好" => create(
        :lexeme,
        kind: :word,
        text: "你好",
        readings: {"pinyin" => "nǐ hǎo", "zhuyin" => "ㄋㄧˇ ㄏㄠˇ"},
        meanings: {"en" => "hello"}
      )
    }
  end

  def page = Nokogiri::HTML(response.body)

  before { use_starter_fixture }

  it "plays the lesson as symbols, a capsule, words and a phrase" do
    user
    get("/starter/hello")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(
      include("data-controller=\"starter-lesson\"", "/zhuyin/ㄋ.opus", "Third tone dips.", "Hello!")
    )
    steps = page.css("[data-starter-lesson-target='step']")
    expect(steps.size).to(eq(4 + 4 + 1 + 3 + 3 + 1))
    expect(steps.size).to(eq(Huayu::StarterTrack.find("hello").steps))
    expect(steps).to(all(have_attribute("hidden")))
    expect(steps.last.text).to(include("你", "Hello!"))
    expect(page.at_css("form[data-starter-lesson-target='form']")["class"]).to(eq("hidden"))
    expect(page.css("form[data-starter-lesson-target='form'] [type='submit']")).to(be_empty)
  end

  it "opens with what the lesson gives, its phrase and translation, its size and minutes, and one start button" do
    user
    get("/starter/hello")

    intro = page.at_css("[data-starter-lesson-target='intro']")
    expect(intro).not_to(have_attribute("hidden"))
    expect(intro.css("p").map { |line| line.text.squish }).to(
      eq(
        [
          "Lesson 1 of 3 · about 5 minutes",
          "You will greet people.",
          I18n.t("starter.intro_goal"),
          "Hello!",
          "4 new symbols · 3 words"
        ]
      )
    )
    expect(intro.css("rt").map(&:text).join).to(include("ㄏㄠˇ"))
    expect(intro.css("button[data-action='starter-lesson#start']").map(&:text)).to(eq(["Start"]))
  end

  it "offers the way straight to the course on the first lesson only and takes it there" do
    user
    get("/starter/goodbye")
    expect(page.css("form[action$='/starter/skip']")).to(be_empty)

    get("/starter/hello")
    form = page.at_css("[data-starter-lesson-target='intro'] form[action$='/starter/skip']")
    expect(form.text).to(eq(I18n.t("starter.intro_skip")))

    post(
      "/starter/skip",
      params: {to: form.at_css("input[name='to']")["value"]},
      headers: {"HTTP_REFERER" => "/en/starter/hello"}
    )
    expect(response).to(redirect_to("/en/course"))
    expect(Learn::Starter.new(user.reload)).to(be_skipped)
  end

  it "plays the phrase on the opening only when somebody recorded it" do
    user
    get("/starter/hello")
    expect(page.css("[data-starter-lesson-target='intro'] [data-controller='audio']")).to(be_empty)

    allow(Huayu::WordClips).to(receive(:for_text) { |text| "said.mp3" if text == "你好" })
    allow(Huayu::WordClips).to(receive(:clip_url).with("said.mp3").and_return("/clip.mp3"))
    get("/starter/hello")
    button = page.at_css("[data-starter-lesson-target='intro'] [data-controller='audio']")
    expect(button["data-audio-url-value"]).to(eq("/clip.mp3"))
  end

  it "keeps the next button of a word above the place to say it aloud" do
    user
    get("/starter/hello")

    cards = page.css("[data-starter-lesson-target='step']").select { |step|
      step.at_css("[data-controller='card-speech']")
    }
    expect(cards).not_to(be_empty)
    cards.each do |card|
      expect(card.to_html.index("starter-lesson#next")).to(be < card.to_html.index("card-speech"))
    end
  end

  it "explains each tone on its own and says the word the way it is spoken" do
    user
    get("/starter/hello")

    expect(response.body).to(include("Third tone: low", "Two third tones in a row", "ㄋㄧˊ ㄏㄠˇ"))
    expect(response.body.scan(/data-card-speech-target="syllable".*?<\/div>/m).last).to(include("ㄏㄠˇ"))
    expect(response.body).to(include("data-card-speech-silence-ms-value"))
  end

  it "grades the words, keeps the symbols and fills the first deck" do
    user
    post(
      "/starter/hello",
      params: {
        symbols: {"ㄋ" => true, "ㄠ" => false}.to_json,
        words: {words["你"].id => true, words["好"].id => false}.to_json
      }
    )

    expect(response).to(redirect_to("/en/starter/hello/done"))
    expect(CourseCompletion.find_by(user:, slug: "starter:hello")).to(have_attributes(score: 1, total: 2))
    expect(user.reload.zhuyin_mastery.keys).to(include("ㄋ", "ㄠ"))
    deck = Collection.desks_for(user).find_by(name: "First words")
    expect(deck.collection_items.pluck(:lexeme_id)).to(contain_exactly(words["你"].id, words["好"].id))
    expect(LexemeMemory.find_by(user:, lexeme: words["你"], facet: :recognition)).not_to(be_state_unseen)

    follow_redirect!
    expect(response.body).to(include("Lesson complete", "Next: Goodbye", "Lesson 1 of 3"))
    expect(page.at_css("section.bg-brand-soft").text.squish).to(match(/You can now say:.*Hello!\s*These 2 words/))
  end

  it "promises the new cards for the day they fall due" do
    user
    post("/starter/hello", params: {words: {words["你"].id => true}.to_json})
    follow_redirect!

    expect(LexemeMemory.find_by(user:, lexeme: words["你"], facet: :recognition).due_at).to(be < 1.hour.from_now)
    expect(response.body).to(include(I18n.t("starter.done_cards")))
  end

  it "keeps the place in the lesson on the device and forgets it once the lesson is done" do
    user
    get("/starter/hello")
    root = page.at_css("[data-controller='starter-lesson']")
    expect(root["data-starter-lesson-slug-value"]).to(eq("hello"))
    expect(root["data-starter-lesson-finished-value"]).to(be_nil)

    get("/starter/hello/done")
    root = page.at_css("[data-controller='starter-lesson']")
    expect(root["data-starter-lesson-slug-value"]).to(eq("hello"))
    expect(root["data-starter-lesson-finished-value"]).to(eq("true"))
  end

  it "closes with the number of the lesson just done, whatever was done before" do
    finish_starter(user, "goodbye", "again")
    post("/starter/hello", params: {symbols: "{}", words: {words["你"].id => true}.to_json})
    follow_redirect!

    expect(page.at_css("section.bg-brand-soft p").text).to(eq("Lesson 1 of 3"))
  end

  it "brings back the learner's weakest symbols once a lesson has no new ones" do
    strong = {"streak" => 5, "seen" => 5, "correct" => 5}
    mastery = %w[ㄋ ㄧ ㄏ ㄠ ㄗ ㄞ ㄐ ㄢ].to_h { |symbol| [symbol, strong] }
    user.update!(
      prefs: user.prefs.merge("zhuyin_mastery" => mastery.merge("ㄏ" => {"streak" => 0, "seen" => 4, "correct" => 1}))
    )

    get("/starter/again")

    expect(response.body).to(include("data-subject=\"ㄏ\""))
    expect(response.body.scan(/data-group="symbols" data-subject="(\S+)"/).flatten.uniq.size).to(
      eq(Huayu::StarterTrack::REFRESH)
    )
  end

  it "hands the learner over to course lesson 1 after the last lesson" do
    use_course_fixture
    finish_starter(user, "hello", "goodbye")

    post("/starter/again", params: {symbols: "{}", words: {words["你好"].id => true}.to_json})
    follow_redirect!

    expect(response.body).to(include("Lesson 3 of 3", "Lesson 1. Hello"))
    expect(page.at_css("#starter-handover")["href"]).to(eq("/en/course/hello"))
    expect(Learn::Starter.new(user.reload)).to(be_done)
  end

  it "points a beginner at the next pre-course lesson when a sitting runs out" do
    user.update!(prefs: user.prefs.merge("study" => {"daily_new_limit" => 0}))
    finish_starter(user, "hello")

    get("/study?mode=today")

    card = page.css("div.bg-card").find { |node| node.text.include?(I18n.t("study.next_heading")) }
    expect(card.text).to(include(I18n.t("next_step.starter.body")))
    expect(card.at_css("a")["href"]).to(eq("/en/starter/goodbye"))
    expect(card.at_css("a").text).to(eq(I18n.t("next_step.starter.title")))
  end

  it "offers course lesson 1 as the next step once the track is done" do
    use_course_fixture
    finish_starter(user)
    allow_any_instance_of(Study::DailyLoad).to(receive(:remaining).and_return(0))

    expect(Learn::NextStep.new(user).call).to(have_attributes(kind: "lesson", subject: "hello"))
  end

  it "shows a card for a word whatever kind of dictionary entry it is" do
    use_starter_fixture(
      {
        "lessons" => [
          {
            "slug" => "store",
            "title" => {"en" => "Store"},
            "symbols" => [],
            "words" => [
              {"zh" => "超商", "en" => "convenience store"},
              {"zh" => "便利商店", "en" => "convenience store (formal name)"},
              {"zh" => "茶", "en" => "tea"}
            ],
            "capsule" => {},
            "phrase" => nil
          }
        ]
      }
    )
    store = create(
      :lexeme,
      kind: :collocation,
      text: "超商",
      readings: {"pinyin" => "chāo shāng", "zhuyin" => "ㄔㄠ ㄕㄤ"}
    )
    shop = create(:lexeme, kind: :word, text: "便利商店", readings: {"pinyin" => "biàn lì shāng diàn"})
    create(:lexeme, kind: :phrase, text: "便利商店", readings: {})
    tea = create(:lexeme, kind: :character, text: "茶", readings: {"pinyin" => "chá", "zhuyin" => "ㄔㄚˊ"})
    user

    get("/starter/store")

    subjects = page.css("[data-group='words']").map { |button| button["data-subject"].to_i }.uniq
    expect(subjects).to(contain_exactly(store.id, shop.id, tea.id))
  end

  it "never offers a distractor that means the same as the answer once the brackets are gone" do
    glosses = {
      "超商" => "convenience store",
      "便利商店" => "convenience store (formal name)",
      "塊" => "Taiwan dollar (spoken)",
      "元" => "Taiwan dollar (on price tags)",
      "茶" => "tea",
      "水" => "water",
      "咖啡" => "coffee"
    }

    20.times do |seed|
      picked = Huayu::StarterTrack.distractors("超商", glosses, count: 3, random: Random.new(seed))
      bases = picked.values.map { |gloss| Huayu::StarterTrack.base_gloss(gloss) }

      expect(picked.keys).not_to(include("便利商店"))
      expect(bases.uniq.size).to(eq(picked.size))
      expect(picked.size).to(eq(3))
    end
  end

  it "prints the phrase the way it is spoken, through the same tone rule as the cards" do
    use_starter_fixture(
      {
        "lessons" => [
          {
            "slug" => "store",
            "title" => {"en" => "Store"},
            "symbols" => [],
            "words" => [],
            "capsule" => {},
            "phrase" => {
              "zh" => "不要，你好！一、二",
              "zhuyin" => "ㄅㄨˋ ㄧㄠˋ ㄋㄧˇ ㄏㄠˇ ㄧ ㄦˋ",
              "en" => "No."
            }
          }
        ]
      }
    )
    user

    get("/starter/store")

    phrase = page.css("section").find { |section| section.text.include?("No.") }
    readings = phrase.css("rt").map(&:text).join(" ")
    expect(readings).to(include("ㄅㄨˊ", "ㄋㄧˊ", "ㄏㄠˇ"))
    expect(readings).not_to(include("ㄅㄨˋ"))
    expect(readings.split).to(include("ㄧ"))
  end

  it "keeps the lessons behind the sign-in", :no_auth do
    get("/starter/hello")

    expect(response).to(redirect_to("/en/login"))
  end

  it "lets a learner skip the track and bring it back" do
    user

    post("/starter/skip", headers: {"HTTP_REFERER" => "/en/course"})
    expect(response).to(redirect_to("/en/course"))
    expect(Learn::Starter.new(user.reload)).to(be_skipped)

    delete("/starter/skip", headers: {"HTTP_REFERER" => "/en/course"})
    expect(Learn::Starter.new(user.reload)).to(be_offered)
  end
end
