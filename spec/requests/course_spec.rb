# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Course" do
  let(:lesson) { Huayu::CourseLessons.find("hello") }

  before do
    Huayu::CourseProgress.forget_words!
    use_course_fixture
  end

  after { Huayu::CourseProgress.forget_words! }

  def page = Nokogiri::HTML(response.body)

  def slots(scope = page) = scope.css("[data-persona-target='slot']")

  it "lists the stages and the lessons inside them" do
    get("/course")

    expect(response).to(have_http_status(:ok))
    expect(page.text).to(include("First weeks", "Your first evening in the flat."))
    expect(response.body).to(include("/course/hello", "/course/scooters"))
  end

  it "shows a lesson with its text, words, grammar and tasks" do
    get("/course/hello")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("data-controller=\"course-task\"", "歡迎", "/grammar/ma"))
  end

  it "opens with the situation and the line the learner will be able to say" do
    get("/course/hello")

    expect(page.text).to(include("Your first evening in the flat.", "我要喝茶，謝謝。", "Tea, please. Thanks."))
  end

  describe "the learner's persona" do
    it "renders every placeholder as a marked default in the text's own language" do
      get("/course/hello")

      mandarin = page.css(".reading-text [data-persona-slot]")
      english = page.css(".layer-translation [data-persona-slot]")
      expect(mandarin.map { |slot| [slot["data-persona-slot"], slot.css(".base").text] }).to(
        include(["name", "小華"], ["country", "美國"])
      )
      expect(mandarin.map { |slot| slot.css("rt").map(&:text) }).to(
        include(%w[ㄒㄧㄠˇ ㄏㄨㄚˊ], %w[ㄇㄟˇ ㄍㄨㄛˊ])
      )
      expect(english.map { |slot| [slot["data-persona-slot"], slot.text] }).to(
        include(["name", "Xiaohua"], ["country", "the United States"])
      )
      expect(slots).to(all(satisfy { |slot| slot["data-persona-state"] == "empty" }))
      expect(page.css("h1 [data-persona-slot='name']").text).to(eq("Xiaohua"))
    end

    it "opens the form from every default in the text" do
      get("/course/hello")

      defaults = page.css(".reading-text [data-persona-slot], .layer-translation [data-persona-slot]")
      expect(defaults).to(all(satisfy { |slot| slot["data-action"].to_s.include?("persona#edit") }))
      expect(defaults).to(
        all(satisfy { |slot| slot["class"].include?("data-[persona-state=empty]:decoration-dashed") })
      )
    end

    it "keeps a placeholder out of the word analysis without breaking its neighbours" do
      get("/course/hello")

      line = page.css(".reading-text").first
      expect(line.css("[data-persona-slot] [data-analyzer-target], [data-persona-slot][data-analyzer-target]")).to(
        be_empty
      )
      expect(line.css("[data-analyzer-target='word']").map(&:text).join).to(include("你好", "你是"))
      expect(line.text).not_to(include("{"))
    end

    it "uses the Russian phrase form and capitalizes it at the start of a sentence" do
      read_in("ru")
      get("/ru/course/hello")

      slot = page.css(".layer-translation [data-persona-form='from']").first
      expect([slot.text, slot["data-persona-lang"], slot["data-persona-opening"]]).to(
        eq(["Из России", "ru", "true"])
      )
    end

    it "keeps every personal value out of the HTML, so one copy serves everyone" do
      get("/course/hello")

      expect(response.body).not_to(match(/\{(?:name|country|age)/))
      form = page.at_css("dialog form")
      expect(form["method"]).to(eq("dialog"))
      expect(form["action"]).to(be_nil)
      expect(form.css("input[name], select[name]")).to(be_empty)
      expect(page.text).to(include(I18n.t("course.persona.privacy")))
    end

    it "offers the form on the index and from every lesson" do
      get("/course")
      expect(page.css("[data-controller='persona'] [data-persona-target='panel'] form")).not_to(be_empty)

      get("/course/where-from")
      expect(page.css("button[data-persona-target='opener'][data-action='persona#edit']").size).to(eq(1))
      expect(page.at_css("[data-controller='persona']")["data-persona-countries-url-value"]).to(
        eq("/course/countries/en")
      )
    end

    it "offers the countries in four groups" do
      get("/course")

      expect(page.css("select[data-persona-target='country'] optgroup").map { |group| group["data-group"] }).to(
        eq(%w[top asia europe world])
      )
    end
  end

  it "labels each speaker in Mandarin with its reading and the learner with a name slot" do
    read_in("ru")
    get("/ru/course/hello")

    labels = page.css(".reading-text > span.mr-2")
    expect(labels.first.css(".base").text).to(eq("安安"))
    expect(labels.first.css("rt").map(&:text)).to(eq(%w[ㄢ ㄢ]))
    learner = labels[1].at_css("[data-persona-slot='name']")
    expect([learner["data-persona-lang"], learner.css(".base").text]).to(eq(["zh", "小華"]))
    expect(page.text).not_to(include("Ан-ан:"))
  end

  describe "a speaker label the dictionary has as a word" do
    before do
      Huayu::TextAnalyzer.reset_vocabulary!
      create(:lexeme, kind: :word, text: "安安", readings: {"zhuyin" => "ㄢ ㄢ", "pinyin" => "ān ān"})
      Huayu::TextAnalyzer.reset_vocabulary!
    end

    after do
      Huayu::CourseCast.reset!
      Huayu::TextAnalyzer.reset_vocabulary!
    end

    def label = page.at_css(".reading-text > span.mr-2")

    it "opens like a word when it is a role" do
      role = {"speakers" => {"安安" => {"zhuyin" => "ㄢ ㄢ", "pinyin" => "ān ān"}}}
      allow(Huayu::CourseCast::DATA).to(receive(:value).and_return(role))

      get("/course/hello")

      word = label.at_css("[data-analyzer-target='word']")
      expect(word["data-action"]).to(eq("click->analyzer#open"))
      expect(JSON.parse(word["data-token"])).to(
        include("text" => "安安", "zhuyin" => "ㄢ ㄢ", "pinyin" => "ān ān")
      )
    end

    it "stays a name when it is a person of the cast" do
      get("/course/hello")

      expect(Huayu::CourseCast.forms).to(include("安安"))
      expect(label.css(".base").text).to(eq("安安"))
      expect(label.at_css("[data-analyzer-target='word']")).to(be_nil)
    end
  end

  it "shows how people really say it on the tab about Taiwan, with both forms for a pair" do
    get("/course/hello")

    notes = page
      .css("#lesson-culture section")
      .find { |section| section.at_css("h3").text == I18n.t("course.usage") }
      .css("li")
    plain, pair = notes.to_a
    expect(plain.text).to(include("你好", "A neutral greeting"))
    expect(plain.text).not_to(include(I18n.t("course.on_the_street")))
    expect(pair.text).to(include("不會", I18n.t("course.on_the_street"), "不客氣", I18n.t("course.in_the_exam")))
  end

  it "lists the words tier under tier, each with its name, count and what it is, with no tabs inside" do
    get("/course/hello")

    words = page.at_css("#lesson-words")
    expect(words.css("[role='tab'], [role='tablist'], [data-controller~='tabs']")).to(be_empty)
    expect(words.css("section[id^='words-']").map { |tier| tier["id"] }).to(eq(%w[words-list words-life words-later]))
    expect(
      words.css("section[id^='words-'] h3").map { |heading|
        [heading.children.first.text.strip, heading.at_css("span").text]
      }
    )
      .to(
        eq(
          [[I18n.t("course.tiers.list"), "1"], [I18n.t("course.tiers.life"), "1"], [I18n.t("course.tiers.later"), "1"]]
        )
      )
    expect(words.text).to(include(I18n.t("course.tiers.list_hint"), I18n.t("course.tiers.life_hint")))
    expect(words.text).to(include(I18n.t("reading.my_words_html", saved: 0, total: 0).split(":").first))
    expect(page.at_css("#words-later").text).to(include(I18n.t("course.tiers.later_hint"), "= 什麼"))
  end

  it "shows under each grammar point the line of the lesson that carries it" do
    get("/course/hello")

    point = page.at_css("#lesson-grammar details#grammar-ma")
    expect(point.at_css(".border-l-2").text).to(include("你好！你是", "Hi! Are you"))
    expect(point.css("[data-persona-slot='name']")).not_to(be_empty)
  end

  describe "culture notes" do
    it "shows the note a lesson links to" do
      get("/course/hello")

      expect(page.at_css("#lesson-culture").text).to(include("Everyone is on LINE", "Phone numbers are for banks."))
    end

    it "shows none on a lesson without one" do
      get("/course/scooters")

      expect(page.text).not_to(include(I18n.t("course.culture")))
    end
  end

  it "adds the situation task and links an authored cloze to its grammar lesson" do
    get("/course/hello")

    tasks = page.css("[data-controller='course-task']")
    expect(tasks.map { |task| task["data-course-task-kind-value"] }).to(eq(%w[situation cloze]))
    expect(tasks.first.text).to(include(I18n.t("course.tasks.situation"), "Someone thanks you."))
    expect(tasks.last.css("[data-course-task-target='note'] a").map { |link| link["href"] }).to(
      include("/en/grammar/ma")
    )
  end

  it "builds a deck out of the words of the level and for life only" do
    %w[你好 歡迎 甚麼].each { |text| create(:lexeme, kind: :word, text:) }

    expect { post("/course/hello/deck") }.to(change(Collection, :count).by(1))
    expect(Collection.last.lexemes.pluck(:text)).to(contain_exactly("你好", "歡迎"))
    expect(Collection.last.name).to(include("Hello, Xiaohua"))
  end

  describe "the rating at the end of a lesson" do
    def frame = Nokogiri::HTML(response.body).at_css("turbo-frame#course-feedback")

    it "keeps one tap of a rating per learner and lesson and marks the chosen one" do
      post("/course/hello/feedback", params: {rating: "partly"})
      post("/course/hello/feedback", params: {rating: "unclear"})

      expect(CourseFeedback.where(user: current_user, slug: "hello").pluck(:rating)).to(eq(["unclear"]))
      expect(frame.css("button[aria-pressed='true']").map { |button| button["value"] }).to(eq(["unclear"]))
    end

    it "keeps an optional note about a mistake next to the rating and thanks for it" do
      post("/course/hello/feedback", params: {rating: "clear"})
      post("/course/hello/feedback", params: {report: "  The second line has a typo.  "})

      feedback = CourseFeedback.find_by(user: current_user, slug: "hello")
      expect([feedback.rating, feedback.report]).to(eq(["clear", "The second line has a typo."]))
      expect(frame.text).to(include(I18n.t("course.feedback.thanks")))
    end

    it "ignores a rating it does not know" do
      post("/course/hello/feedback", params: {rating: "great"})

      expect(CourseFeedback.find_by(user: current_user, slug: "hello").rating).to(be_nil)
    end

    it "shows the three ratings and the report link at the end of the exercises" do
      get("/course/hello")

      buttons = page.css("#lesson-exercises turbo-frame#course-feedback button[name=rating]")
      expect(buttons.map(&:text).map(&:squish)).to(
        eq(%w[clear partly unclear].map { |key| I18n.t("course.feedback.#{key}") })
      )
      expect(page.at_css("#lesson-exercises turbo-frame#course-feedback summary").text.squish).to(
        eq(I18n.t("course.feedback.report"))
      )
    end
  end

  it "completes a lesson on the server once its exercises are answered" do
    post("/course/hello/place", params: {tab: "exercises", answers: lesson.task_keys.index_with(true)}, as: :json)

    completion = CourseCompletion.find_by(user: current_user, slug: "hello")
    expect([completion.score, completion.total]).to(eq([2, 2]))
    expect(completion.completed_at).to(be_present)
    expect(response.parsed_body).to(eq("score" => 2, "total" => 2, "completed" => true))
  end

  it "shows the progress page with the level breakdown" do
    get("/course/progress")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("TOCFL Novice 1"))
  end

  it "answers with not found for a lesson that does not exist", :no_auth do
    sign_in(create(:user))

    get("/course/no-such-lesson")

    expect(response).to(have_http_status(:not_found))
  end

  it "gives the lesson text the same reading tools as the reader" do
    get("/course/hello")

    expect(page.css(".reading-line").size).to(eq(lesson.lines.size))
    expect(page.css(".reading-line [data-action='reading#toggleLine']").size).to(eq(lesson.lines.size))
  end

  context("for a visitor with no account", :no_auth) do
    it "lets the shelf, a lesson and the countries be read without a session" do
      ["/course", "/course/hello", "/course/countries/en"].each do |path|
        get(path)

        expect(response).to(have_http_status(:ok), path)
        expect(response.headers["Cache-Control"]).to(include("public"), path)
        expect(response.headers["Set-Cookie"].to_s).not_to(include("_taiwancards_session"), path)
      end
    end

    it "serves a lesson with nothing about the learner in it, only the marked defaults" do
      get("/course/hello")

      expect(response.body).not_to(match(/\{(?:name|country|age)/))
      expect(slots.map { |slot| slot["data-persona-state"] }.uniq).to(eq(["empty"]))
      expect(page.css(".reading-text [data-persona-slot='name']").map { |slot| slot.css(".base").text }.uniq).to(
        eq(["小華"])
      )
      expect(page.at_css("[data-controller='persona']")["data-persona-readings-url-value"].to_s).not_to(
        include("name=")
      )
      expect(response.headers["Cache-Control"]).to(include("public"))
    end

    it "lets the tasks be done in the page and asks for a sign-in only to keep the score" do
      get("/course/hello")

      expect(page.css("[data-controller='course-task']")).not_to(be_empty)
      expect(page.css("form[action$='/deck'], form[action$='/feedback']")).to(be_empty)
      expect(page.css("a[href$='/login']").map(&:text)).to(include(I18n.t("course.sign_in")))
    end

    it "keeps the progress page and every write behind the login" do
      get("/course/progress")
      expect(response).to(redirect_to(login_path))

      post("/course/hello/place", params: {tab: "text"})
      expect(response).to(redirect_to(login_path))
      expect(CourseCompletion.count).to(eq(0))

      post("/course/hello/feedback", params: {rating: "clear"})
      expect(response).to(redirect_to(login_path))
      expect(CourseFeedback.count).to(eq(0))
    end
  end

  describe "the countries for the persona form", :no_auth do
    before { use_country_fixture }

    it "keeps the order of the file: groups, ranked first, the rest alphabetical in the interface language" do
      get("/course/countries/de")

      rows = response.parsed_body
      expect(rows.map { |row| row["code"] }).to(eq(%w[TW JP DE AD AT]))
      expect(rows.first).to(
        include("zh" => "臺灣", "en" => "Taiwan", "name" => "Taiwan", "from" => "aus Taiwan", "group" => "top")
      )
    end

    it "sorts the unranked countries by their name in each language" do
      get("/course/countries/ru")

      expect(response.parsed_body.map { |row| row["name"] }.last(2)).to(eq(%w[Австрия Андорра]))
      expect(response.parsed_body.find { |row| row["code"] == "DE" }).to(include("in" => "в Германии"))
    end

    it "carries the Taiwan reading of each country and the word it opens when the dictionary has it" do
      rows = CourseFixture::COUNTRIES.map { |row| row.merge("zhuyin" => "ㄊㄞˊ ㄨㄢ", "pinyin" => "táiwān") }
      use_country_fixture(rows.first(1))
      Huayu::TextAnalyzer.reset_vocabulary!
      create(:lexeme, kind: :word, text: "臺灣", readings: {"zhuyin" => "ㄊㄞˊ ㄨㄢ", "pinyin" => "tái wān"})
      Huayu::TextAnalyzer.reset_vocabulary!

      get("/course/countries/en")

      row = response.parsed_body.first
      expect(row).to(include("zhuyin" => "ㄊㄞˊ ㄨㄢ", "pinyin" => "táiwān"))
      expect(row["token"]).to(include("text" => "臺灣", "zhuyin" => "ㄊㄞˊ ㄨㄢ", "pinyin" => "táiwān"))
      expect(row["token"]["lexemeId"]).to(be_present)
    ensure
      Huayu::TextAnalyzer.reset_vocabulary!
    end

    it "gives the plain name in a language without phrase forms" do
      get("/course/countries/id")

      expect(response.parsed_body.find { |row| row["code"] == "DE" }).to(
        eq(
          "code" => "DE",
          "group" => "europe",
          "zh" => "德國",
          "en" => "Germany",
          "name" => "Jerman"
        )
      )
    end
  end

  describe "the level test" do
    let(:exam_data) do
      stages = CourseFixture::DATA["stages"].map(&:dup)
      stages.first["exam"] = CourseFixture::DATA["lessons"].first["exercises"]
      CourseFixture::DATA.merge("stages" => stages)
    end

    before { use_course_fixture(exam_data) }

    it "serves the test for a stage" do
      get("/course/exam/novice1")

      expect(response).to(have_http_status(:ok))
      expect(page.css("[data-controller~='course-quiz']")).not_to(be_empty)
    end

    it "records a finished test under its stage, capped at the number of questions" do
      post("/course/exam/novice1", params: {score: 9_999})

      completion = CourseCompletion.find_by(user: current_user, slug: "exam:novice1")
      expect([completion.score, completion.total]).to(eq([2, 2]))
      expect(response).to(redirect_to(course_exam_path("novice1")))
    end
  end

  describe "the real course data" do
    before { Huayu::CourseLessons.reset! }

    it "introduces each character in the lesson where they first speak, and only there" do
      allow(Huayu::CourseLessons::DATA).to(receive(:value).and_call_original)
      Huayu::CourseLessons.reset!
      read_in("ru")
      get("/ru/course/hello")

      cast = page.at_css("#course-cast-heading").parent
      expect(cast.at_css("#course-cast-heading").text).to(eq("Кто в этом уроке"))
      expect(cast.css("li").size).to(eq(1))
      expect(cast.css("li .base").map(&:text).join).to(eq("安安"))
      expect(cast.text).to(include("Ан-ан", Huayu::CourseCast.find("安安").intro(:ru)))

      get("/ru/course/classmates")
      expect(page.css("#course-cast-heading + ul > li").size).to(eq(2))

      get("/ru/course/what-is-this")
      expect(page.at_css("#course-cast-heading")).to(be_nil)
    end

    it "shows a name of the cast inside a line as one unit with its own reading, never as dictionary characters" do
      allow(Huayu::CourseLessons::DATA).to(receive(:value).and_call_original)
      Huayu::CourseLessons.reset!
      read_in("ru")
      cookies[:readings] = "pinyin"

      get("/ru/course/hello")
      line = page.css(".reading-line").find { |row|
        row.css("[data-cast] .base").map(&:text).join.include?("林詩安")
      }
      runs = line.css(".reading-text [data-cast] > .zy-run")
      words = line.css(".reading-text [data-analyzer-target='word']").map { |word|
        JSON.parse(word["data-token"])["text"]
      }
      expect(runs.map { |run| run.css(".base").map(&:text).join }).to(eq(%w[林詩安 安安]))
      expect(runs.first.css("rt").map(&:text)).to(eq(%w[ㄌㄧㄣˊ ㄕ ㄢ]))
      expect(words).not_to(include("林", "詩", "安", "安安"))
      expect(line.at_css(".py-line").text).to(include("lín shī ān", "ān ān"))

      get("/ru/course/what-for-lunch")
      line = page.css(".reading-line").find { |row| row.at_css(".reading-text").text.include?("Amy") }
      expect(line.css(".reading-text [data-cast] > .zy-run").map(&:text).first).to(start_with("Amy姐"))
      expect(line.at_css(".py-line").text).to(include("Amy jiě"))
    end

    it "renders the first lesson of every stage" do
      Huayu::CourseLessons.stages.each do |stage|
        first = Huayu::CourseLessons.by_stage[stage.slug].first

        get("/course/#{first.slug}")

        expect(response).to(have_http_status(:ok), first.slug)
        expect(response.body).not_to(match(/\{(?:name|country|age)/), first.slug)
      end
    end
  end

  it "counts one day of lessons as one day" do
    Huayu::CourseLessons.lessons.first(2).each do |lesson|
      CourseCompletion.record(user: @authenticated_user, slug: lesson.slug, score: 1, total: 1)
    end

    get("/course/progress")

    expect(response.body).to(include("1 day, 2 lessons"))
  end
end
