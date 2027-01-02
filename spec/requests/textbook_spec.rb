# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Textbook" do
  before {
    sign_in(create(:user, restricted_content: true))
    TextbookLesson.create!(
      book: 1,
      lesson: 1,
      title_en: "Welcome!",
      title_zh: "歡迎！",
      title_ru: "Добро пожаловать!",
      summary_html: "<h2>Key Grammar</h2><p>English text</p>",
      summary_html_ru: "<h2>Ключевая грамматика</h2><p>Русский текст</p>",
      vocabulary: [
        {
          "name" => "B1L01-01",
          "traditional" => "謝謝",
          "pinyin" => "xièxie",
          "meaning" => "thank you",
          "meaning_ru" => "спасибо",
          "category" => "V",
          "audio" => "B1L01-01.mp3"
        }
      ]
    )
  }

  def page = response.parsed_body

  it "lists books and lessons" do
    get("/textbook")
    expect(response.body).to(include("Welcome!").and(include("歡迎！")))
  end

  it "gives every book its own tab, remembered in the address" do
    TextbookLesson.create!(
      book: 2,
      lesson: 1,
      title_en: "Second book",
      vocabulary: [{"traditional" => "茶"}, {"traditional" => "水"}]
    )

    get("/textbook")

    tabs = page.css("[data-controller='tabs'] [role='tab']")
    expect(tabs.pluck("data-tab-name")).to(eq(%w[book-1 book-2]))
    expect(page.at_css("[data-controller='tabs']")["data-tabs-fragment-value"]).to(eq("true"))
    expect(page.at_css("#book-2").text).to(
      include("Second book").and(include(I18n.t("textbook.words_count", count: 2)))
    )
  end

  it "lists lessons without loading their summaries, content or whole vocabulary" do
    sql = TextbookLesson.listed.to_sql

    expect(sql).to(include("jsonb_array_length(vocabulary)"))
    expect(sql).not_to(match(/summary_html|content|\*/))
  end

  it "shows the lesson summary in the current locale" do
    get("/textbook/1/1")
    expect(response.body).to(include("Key Grammar").and(include("謝")))

    sign_in(create(:user, locale: "ru", restricted_content: true))
    in_locale(:ru) { get("/textbook/1/1") }
    expect(response.body).to(include("Ключевая грамматика").and(include("спасибо")))
  end

  it "marks the lesson vocabulary as known for the signed-in user" do
    me = Current.user
    thanks = create(:lexeme, kind: :word, text: "謝謝")

    post("/textbook/1/1/known")

    expect(response).to(redirect_to(textbook_lesson_path(book: 1, lesson: 1)))
    expect(flash[:notice]).to(eq(I18n.t("textbook.marked_known", count: 1)))
    memories = LexemeMemory.owned_by(me).where(lexeme: thanks)
    expect(memories.pluck(:facet)).to(contain_exactly("recognition", "reading"))
    expect(memories).to(all(be_state_review))
  end

  it "marks the meaning of the lesson vocabulary without its reading" do
    me = Current.user
    thanks = create(:lexeme, kind: :word, text: "謝謝")

    post("/textbook/1/1/known", params: {only: "meaning"})

    expect(flash[:notice]).to(eq(I18n.t("textbook.marked_meaning", count: 1)))
    memories = LexemeMemory.owned_by(me).where(lexeme: thanks)
    expect(memories.pluck(:facet, :state)).to(contain_exactly(%w[recognition review], %w[reading unseen]))
  end

  describe "a lesson with structured content" do
    let(:content) { JSON.parse(file_fixture("textbook/content.json").read) }
    let!(:structured) do
      TextbookLesson.create!(
        book: 1,
        lesson: 2,
        title_en: "Tea",
        title_ru: "Чай",
        title_zh: "喝茶",
        summary_html_ru: "<p>Старый конспект</p>",
        content:,
        vocabulary: [
          {
            "name" => "B1L02-I-01",
            "traditional" => "喝",
            "pinyin" => "scraped-he",
            "category" => "V",
            "meaning" => "to drink",
            "meaning_ru" => "пить",
            "audio" => "B1L02-I-01.mp3"
          },
          {
            "name" => "B1L02-I-02",
            "traditional" => "茶",
            "category" => "N",
            "meaning" => "tea",
            "meaning_ru" => "чай"
          },
          {
            "name" => "B1L02-I-03",
            "traditional" => "謝謝",
            "category" => "V",
            "meaning" => "thanks",
            "meaning_ru" => "спасибо"
          },
          {
            "name" => "B1L02-II-01",
            "traditional" => "說話",
            "category" => "V",
            "meaning" => "to speak",
            "meaning_ru" => "говорить"
          },
          {
            "name" => "B1L02-II-02",
            "traditional" => "小王",
            "category" => "",
            "meaning" => "Xiao Wang",
            "meaning_ru" => "Сяо Ван"
          },
          {
            "name" => "B1L02-II-03",
            "traditional" => "天氣很好",
            "category" => "Ph",
            "meaning" => "nice weather",
            "meaning_ru" => "хорошая погода"
          }
        ]
      )
    end

    let!(:drink) do
      create(
        :lexeme,
        kind: :word,
        text: "喝",
        readings: {"zhuyin" => "ㄏㄜ", "pinyin" => "hē"},
        meanings: {"ru" => "пить"}
      )
    end

    let!(:tea_word) { create(:lexeme, kind: :word, text: "茶", meanings: {"ru" => "чай"}) }
    let!(:speak) { create(:lexeme, kind: :word, text: "說話", meanings: {"ru" => "говорить"}) }
    let!(:weather) {
      create(:lexeme, kind: :phrase, text: "天氣很好", meanings: {"ru" => "хорошая погода"})
    }
    let!(:characters) do
      {
        "喝" => create(:lexeme, kind: :character, text: "喝", data: {"radical" => "口", "difficulty" => 30}),
        "茶" => create(:lexeme, kind: :character, text: "茶", data: {"radical" => "艸", "difficulty" => 20}),
        "說" => create(:lexeme, kind: :character, text: "說", data: {"radical" => "言", "difficulty" => 40}),
        "謝" => create(:lexeme, kind: :character, text: "謝", data: {"radical" => "言", "difficulty" => 50})
      }
    end

    it "keeps the present page for a lesson without content" do
      get("/textbook/1/1")

      expect(page.at_css("[data-tab-name='summary']")).to(be_present)
      expect(page.css("[data-controller~='cloze']")).to(be_empty)
    end

    it "renders one analyzer scope with one panel for every tab" do
      get("/textbook/1/2")

      expect(page.css("[data-controller~='analyzer']").size).to(eq(1))
      expect(page.css("[data-analyzer-target='panel']").size).to(eq(1))
      expect(page.css("[data-analyzer-target='popover']").size).to(eq(1))
      tabs = page.css("[data-tabs-fragment-value='true'] > [role='tablist'] [role='tab']").pluck("data-tab-name")
      expect(tabs).to(eq(%w[texts words grammar characters exercises]))
      expect(page.text).not_to(include("Старый конспект"))
      expect(page.at_css("h1")).to(have_attributes(text: "Чай").and(satisfy { |h1| h1["lang"] == "ru" }))
    end

    it "shows the texts as clickable lines with translations hidden per line and Russian roles" do
      get("/textbook/1/2")

      line = page.at_css("#text-talk .reading-line")
      expect(line.css("[data-analyzer-target='word']").map(&:text).join).to(include("喜", "茶"))
      expect(line.at_css(".layer-translation").text).to(eq("Ты любишь пить чай?"))
      expect(line.at_css("[data-action='reading#toggleLine']")).to(be_present)
      expect(line.text).to(include("Учитель"))
      expect(page.at_css("#lesson-texts li").css("[data-analyzer-target='word']").map(&:text).join).to(eq("喜歡"))
    end

    it "lists the vocabulary by list with site readings, never the scraped pinyin" do
      get("/textbook/1/2")

      words = page.at_css("#lesson-words")
      expect(words.text).to(
        include(
          "пить",
          "Сяо Ван",
          "хорошая погода",
          I18n.t("textbook.lesson_page.extra_vocabulary")
        )
      )
      expect(words.at_css(".zhuyin").text).to(eq("ㄏㄜ"))
      expect(words.at_css(".pinyin").text).to(eq("hē"))
      expect(words.text).not_to(include("scraped-he"))
      expect(words.css("[data-audio-url-value]").size).to(eq(1))
      expect(words.at_css("form[action$='/textbook/1/2/deck']")).to(be_present)
      words.css("rt, rp").each(&:remove)
      expect(words.text).to(include("Глагол", "我喝水。"))
    end

    it "renders a cloze line as tokens with gap controls and a bank" do
      get("/textbook/1/2")

      cloze = page.at_css("[data-controller='cloze']")
      expect(JSON.parse(cloze["data-cloze-answers-value"])).to(eq(%w[喜歡 茶]))
      expect(cloze.css("[data-cloze-target='gap'] button").pluck("data-index")).to(eq(%w[0 1]))
      expect(cloze.css("[data-cloze-target='gap'] template").size).to(eq(2))
      expect(cloze.css("[data-cloze-target='word']").map(&:text)).to(eq(%w[茶 喜歡 水]))
      expect(cloze.css("[data-cloze-target='reveal']")).to(all(satisfy { |node| node.key?("hidden") }))
    end

    it "shuffles order tiles and pair answers without handing over the solution" do
      get("/textbook/1/2")

      order = page.at_css("[data-course-task-kind-value='order']")
      tiles = order.css("[data-course-task-target='chunk']").map(&:text)
      expect(tiles).to(contain_exactly("他", "明天", "來", "去"))
      expect(tiles.first(3)).not_to(eq(%w[他 明天 來]))
      expect(JSON.parse(order["data-course-task-accepts-value"])).to(eq(["明天他來"]))
      pair = page.at_css("[data-course-task-kind-value='pair']")
      expect(pair.css("[data-course-task-target='right']").pluck("data-slot")).not_to(eq(%w[0 1 2]))
      truth = page.at_css("[data-course-task-kind-value='truth']")
      expect(truth["data-course-task-answer-value"]).to(eq("1"))
      expect(page.css("[data-controller='course-quiz']").pluck("data-course-quiz-total-value")).to(
        eq(%w[3 1 0])
      )
    end

    it "shows the characters met for the first time, by difficulty and by radical" do
      TextbookLesson.find_by(book: 1, lesson: 1).update!(vocabulary: [{"traditional" => "謝謝"}])
      water = create(:lexeme, kind: :word, text: "喝水")
      LexemeLink.create!(parent: water, child: characters["喝"])

      get("/textbook/1/2")

      by_difficulty = page.css("#characters-difficulty article").map { |card|
        card.at_css("[data-analyzer-target='word']").text
      }
      expect(by_difficulty.first(3)).to(eq(%w[茶 喝 說]))
      expect(by_difficulty).not_to(include("謝"))
      speech = page.css("#characters-radical section").find { |family| family.text.include?("言") }
      expect(speech.css("article").size).to(eq(1))
      expect(speech.text).to(include("謝"))
      expect(page.at_css("#characters-difficulty").text).to(include("喝水"))
      expect(page.css("details[data-hanzi-writer-lazy-value='true']")).to(all(satisfy { |node| node["open"].nil? }))
    end

    it "orders the other words of a character as learner words: levelled first, then frequent, then short" do
      {
        "喝喝喝喝喝" => {"freq_rank" => 1},
        "喝酒" => {"freq_rank" => 10},
        "喝水" => {"tocfl_level" => "A2", "freq_rank" => 900},
        "好喝" => {"tocfl_level" => "Novice1", "freq_rank" => 950},
        "喝茶吧" => {"freq_rank" => 10}
      }.each do |text, data|
        LexemeLink.create!(parent: create(:lexeme, kind: :word, text:, data:), child: characters["喝"])
      end

      get("/textbook/1/2")

      card = page.css("#characters-difficulty article").find { |article|
        article.at_css("[data-analyzer-target='word']").text == "喝"
      }
      row = card.css(".flex-wrap").find { |node| node.text.include?(I18n.t("textbook.lesson_page.words")) }
      expect(row.css("[data-analyzer-target='word']").map(&:text)).to(eq(%w[好喝 喝水 喝酒 喝茶吧]))
    end

    it "quotes Mandarin inside Russian prose compactly, without readings" do
      get("/textbook/1/2")

      quoted = page.at_css("#lesson-texts li [data-analyzer-target='word']")
      expect(quoted.css("ruby")).to(be_empty)
      expect(quoted["class"]).not_to(include("mx-0.5"))
      expect(page.css("#lesson-texts .reading-line [data-analyzer-target='word']").pluck("class")).to(
        all(include("mx-0.5"))
      )
    end

    it "explains a task kind only on its first item in a group" do
      drill = content["grammar"].first["groups"].first
      drill["exercises"].insert(1, drill["exercises"].first.deep_dup)
      structured.update!(content:)

      get("/textbook/1/2")

      heads = page.css("#group-like-drill li > p:first-child").map { |head| head.css("span").map(&:text) }
      expect(heads.first(2)).to(eq([["1.", I18n.t("textbook.lesson_page.tasks.cloze")], ["2."]]))
      expect(heads[2]).to(eq(["3.", I18n.t("textbook.lesson_page.tasks.order")]))
    end

    it "leaves out the lesson sentence of a word when its note already quotes it" do
      content["vocabulary_notes"].first["examples"] << {"zh" => "你喜歡喝茶嗎？", "ru" => "Любишь чай?"}
      structured.update!(content:)

      get("/textbook/1/2")

      drink = page.css("#lesson-words li").find { |row| row.text.include?("пить") }
      expect(drink.text).not_to(include(I18n.t("textbook.lesson_page.in_lesson")))
    end

    it "builds a personal deck from the lesson vocabulary" do
      me = Current.user
      expect { post("/textbook/1/2/deck") }.to(change(Collection, :count).by(1))

      desk = Collection.order(:id).last
      expect(response).to(redirect_to(my_desk_path(desk)))
      expect(desk.user).to(eq(me))
      expect(desk.lexemes).to(contain_exactly(drink, tea_word, speak, weather))
      expect(desk.settings).to(eq({}))
      expect(desk.study_settings.effective_facets).to(eq(%w[recognition production]))
    end
  end
end
