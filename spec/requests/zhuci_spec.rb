# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Mood particles" do
  def particle(
    text,
    rank:,
    family: "taiwan",
    sole_sense: false,
    variants: nil,
    examples: nil,
    senses: nil,
    by_head: nil,
    readings: {"pinyin" => "la", "zhuyin" => "˙ㄌㄚ"}
  )
    create(
      :lexeme,
      kind: :particle,
      text:,
      readings:,
      meanings: {"en" => "summary of #{text}", "ru" => "суть #{text}"},
      data: {
        "rank" => rank,
        "family" => family,
        "corpus" => 100,
        "sole_sense" => sole_sense,
        "by_head" => by_head,
        "variants" => variants,
        "force" => {"en" => "force of #{text}", "ru" => "сила #{text}"},
        "body" => {"en" => ["body of #{text}"], "ru" => ["разбор #{text}"]},
        "senses" => senses,
        "examples" => examples
      }.compact
    )
  end

  it "lists the particles from the commonest down" do
    particle("喔", rank: 2)
    particle("啦", rank: 1)

    get("/zhuci")

    expect(response).to(have_http_status(:ok))
    expect(response.body.index("啦")).to(be < response.body.index("喔"))
  end

  it "groups the particles under their headings, with the grammar pointer for 了 among the core ones" do
    particle("嗎", rank: 1, family: "core")
    particle("就好", rank: 2, family: "tails")
    particle("了吧", rank: 3, family: "cluster")

    get("/zhuci")

    body = response.body
    core = body.index("id=\"core\"")
    tails = body.index("id=\"tails\"")
    cluster = body.index("id=\"cluster\"")
    expect([core, tails, cluster]).to(all(be_present))
    expect(core).to(be < tails)
    expect(tails).to(be < cluster)
    expect(body.index("summary of 就好")).to(be_between(tails, cluster))
    expect(body.index("id=\"p-了\"")).to(be_between(core, tails))
    expect(body).to(include(grammar_lesson_path("le-change-of-state")))
    expect(body).not_to(include("id=\"taiwan\""))
  end

  it "builds the chat-spelling table from the variants the particles carry" do
    particle(
      "嗎",
      rank: 1,
      family: "core",
      variants: [
        {"text" => "ㄇ", "write" => false, "chat" => true},
        {"text" => "咩", "forms" => [], "write" => false, "chat" => true},
        {"text" => "麼 / 嚜", "forms" => %w[麼 嚜], "write" => false, "chat" => false}
      ]
    )
    particle(
      "啊",
      rank: 2,
      family: "core",
      variants: [{"text" => "R / r", "forms" => %w[R r], "write" => false, "chat" => true}]
    )

    get("/zhuci")

    table = response.body[/<table.*?<\/table>/m]
    expect(table).to(include("ㄇ", "咩", "R r"))
    expect(table).not_to(include("嚜"))
    expect(table).to(include("惹"))
    expect(table.index("嗎")).to(be < table.index("啊"))
  end

  it "shows the clusters without a card as rows that lead to the use they belong to" do
    particle("嗎", rank: 1, family: "core", senses: [sense("ma_neutral", "A plain question", "asks")])
    particle("了吧", rank: 2, family: "cluster")

    get("/zhuci")

    expect(response.body).to(include("了嗎"))
    expect(response.body).to(include("#{zhuci_entry_path("嗎")}#ma_neutral"))
    expect(response.body).to(include("A plain question"))
    expect(response.body).to(include(I18n.t("zhuci.speech_making")))
  end

  it "keeps the general sections and the notes on the list page, with links that lead somewhere" do
    get("/zhuci")

    body = response.body
    %w[stacking lengthening doubling sentence_initial question_tags not_particles].each do |key|
      expect(body).to(include(CGI.escapeHTML(I18n.t("zhuci.sections.#{key}"))))
    end

    expect(body).to(include(grammar_lesson_path("mei-you-tag-question")))
    expect(body).to(include(grammar_lesson_path("de-hua-if")))
    expect(body).to(include("唄"))
  end

  it "reads the general sections in Russian in the Russian interface" do
    read_in("ru")

    in_locale(:ru) { get("/zhuci") }

    expect(response.body).to(include("нанизываются"))
    expect(response.body).to(include(I18n.t("zhuci.families.chat", locale: :ru)))
  end

  it "shows the detail page with its examples" do
    particle(
      "啦",
      rank: 1,
      examples: [
        {
          "zh" => "好啦好啦",
          "en" => "alright alright",
          "ru" => "ладно, ладно",
          "note_en" => "half exasperated",
          "note_ru" => "полудосада"
        }
      ]
    )

    get("/zhuci/#{CGI.escape("啦")}")

    expect(Nokogiri::HTML(response.body).text).to(include("好啦好啦"))
    expect(response.body).to(include("half exasperated"))
    expect(response.body).to(include("body of 啦"))
  end

  it "reads the Russian side of an entry in the Russian interface" do
    read_in("ru")
    particle(
      "啦",
      rank: 1,
      examples: [
        {
          "zh" => "好啦",
          "en" => "alright",
          "ru" => "ладно",
          "note_en" => "warm",
          "note_ru" => "по-доброму"
        }
      ]
    )

    in_locale(:ru) { get("/zhuci/#{CGI.escape("啦")}") }

    expect(response.body).to(include("полудосада").or(include("по-доброму")))
    expect(response.body).to(include("разбор 啦"))
  end

  def sense(key, title, gist, lessons: nil)
    {
      "key" => key,
      "title_en" => title,
      "title_ru" => "#{title} ru",
      "gist_en" => gist,
      "gist_ru" => "#{gist} ru",
      "lessons" => lessons
    }.compact
  end

  def clip_for(text)
    Huayu::ListeningClips::Row.new(
      text:,
      level: "A1",
      clip: "common_voice_zh-TW_1.mp3",
      en: nil,
      ru: nil,
      vi: nil,
      de: nil,
      ind: nil,
      ja: nil
    )
  end

  it "lays the examples out by sense, with the recording of a pool sentence and the lesson a sense links to" do
    allow(Huayu::ListeningClips).to(receive(:for_text).and_return(nil))
    allow(Huayu::ListeningClips).to(receive(:for_text).with("不要擔心啦").and_return(clip_for("不要擔心啦")))
    particle(
      "啦",
      rank: 1,
      senses: [
        sense("la_news", "Announcing a change", "了 and 啊 run together"),
        sense("la_brush_off", "Waving it away", "pushes the idea aside", lessons: ["suoyila-thats-why"])
      ],
      examples: [
        {"zh" => "來啦！", "sense" => "la_news", "en" => "Coming!", "note_en" => "answering a call"},
        {
          "sentence" => "不要擔心啦",
          "sentence_id" => "019fb422-01d3-707f-a22e-47da8b61c4cc",
          "zh" => "不要擔心啦。",
          "sense" => "la_brush_off",
          "en" => "Don't you worry.",
          "note_en" => "soothing"
        }
      ]
    )

    get("/zhuci/#{CGI.escape("啦")}")

    body = response.body
    page = Nokogiri::HTML(body)
    expect(page.at_css("#la_news").text).to(include("來啦！"))
    expect(page.at_css("#la_news").text).not_to(include("不要擔心啦。"))
    expect(page.at_css("#la_brush_off").text).to(include("不要擔心啦。"))
    expect(body.scan("Waving it away").size).to(eq(2))
    expect(body).to(include("pushes the idea aside"))
    expect(body).to(include("common_voice_zh-TW_1"))
    expect(body).to(include(sentence_path("019fb422-01d3-707f-a22e-47da8b61c4cc")))
    expect(body).to(include(grammar_lesson_path("suoyila-thats-why")))
  end

  it "keeps a one-sense particle looking like a plain list of examples" do
    particle(
      "罷了",
      rank: 1,
      senses: [sense("bale_merely", "Merely", "only this")],
      examples: [
        {
          "zh" => "我只是說說罷了。",
          "sense" => "bale_merely",
          "en" => "I was only saying.",
          "note_en" => "bookish"
        }
      ]
    )

    get("/zhuci/#{CGI.escape("罷了")}")

    expect(Nokogiri::HTML(response.body).text).to(include("我只是說說罷了。"))
    expect(response.body).not_to(include("Merely"))
  end

  it "counts the uses of each particle on the list" do
    particle("啦", rank: 1, senses: [sense("a", "One", "first"), sense("b", "Two", "second")])

    get("/zhuci")

    expect(response.body).to(include("2 uses"))
  end

  it "offers the particle from a grammar lesson that one of its senses links to" do
    particle("啦", rank: 1, senses: [sense("la_hedge", "Hedging", "rounds off", lessons: ["suoyila-thats-why"])])

    get(grammar_lesson_path("suoyila-thats-why"))

    expect(response.body).to(include(zhuci_entry_path("啦")))
  end

  it "sends a variant spelling to the particle that owns it" do
    particle(
      "啊",
      rank: 1,
      variants: [{"text" => "呀", "zhuyin" => "˙ㄧㄚ", "ru" => "после гласного"}]
    )

    get("/zhuci/#{CGI.escape("呀")}")

    expect(response).to(redirect_to(zhuci_entry_path("啊")))
  end

  it "finds a chat spelling under every form it lists, zhuyin letters and Latin ones included" do
    particle("嗎", rank: 1, family: "core", variants: [{"text" => "ㄇ"}, {"text" => "咩", "forms" => []}])
    particle("嘛", rank: 2, family: "core", variants: [{"text" => "咩"}])
    particle("啊", rank: 3, family: "core", variants: [{"text" => "R / r", "forms" => %w[R r]}])
    particle("的", rank: 4, family: "core", variants: [{"text" => "der"}])

    expect(Zhuci::Finder.call("ㄇ").text).to(eq("嗎"))
    expect(Zhuci::Finder.call("咩").text).to(eq("嘛"))
    expect(Zhuci::Finder.call("r").text).to(eq("啊"))
    expect(Zhuci::Finder.call("R / r")).to(be_nil)
    expect(Zhuci::Finder.call("der").text).to(eq("的"))

    get("/zhuci/der")

    expect(response).to(redirect_to(zhuci_entry_path("的")))
  end

  it "sends 了 and its chat spellings to the grammar pointer on the list" do
    get("/zhuci/#{CGI.escape("惹")}")

    expect(response).to(redirect_to(zhuci_path(anchor: "p-了")))
  end

  it "tells on the detail page where a spelling is written and whether to write it" do
    particle(
      "喔",
      rank: 1,
      variants: [
        {"text" => "哦", "write" => true, "chat" => false, "where_en" => "everywhere", "en" => "common"},
        {"text" => "ㄛ", "write" => false, "chat" => true, "where_en" => "PTT, YouTube comments", "en" => "zhuyin o"}
      ]
    )

    get("/zhuci/#{CGI.escape("喔")}")

    expect(response.body).to(include("PTT, YouTube comments"))
    expect(response.body).to(include(I18n.t("zhuci.write_yes")))
    expect(response.body).to(include(CGI.escapeHTML(I18n.t("zhuci.write_no"))))
  end

  it "keeps a particle off grammar lessons that only share its character" do
    particle(
      "的",
      rank: 1,
      family: "core",
      by_head: false,
      senses: [sense("de_assure", "It will", "vouches", lessons: ["hui-de-assurance"])]
    )

    get(grammar_lesson_path("de-possessive"))
    expect(response.body).not_to(include(zhuci_entry_path("的")))

    get(grammar_lesson_path("hui-de-assurance"))
    expect(response.body).to(include(zhuci_entry_path("的")))
  end

  it "answers a particle we have no article on with a not-found page" do
    get("/zhuci/#{CGI.escape("嘸")}")

    expect(response).to(have_http_status(:not_found))
  end

  it "sends the dictionary page to the particle when the word is nothing but the particle" do
    particle("齁", rank: 1, sole_sense: true)
    create(:lexeme, kind: :word, text: "齁", meanings: {"en" => "sentence-final particle"})

    get("/dict/#{CGI.escape("齁")}")

    expect(response).to(redirect_to(zhuci_entry_path("齁")))
  end

  it "keeps the dictionary page when the word carries more than the particle" do
    particle("吧", rank: 1)
    create(:lexeme, kind: :word, text: "吧", meanings: {"en" => "particle; bar, pub"}, readings: {"pinyin" => "ba"})

    get("/dict/#{CGI.escape("吧")}")

    expect(response).to(have_http_status(:ok))
  end

  it "offers the particle from the character page" do
    particle("喔", rank: 1)
    create(:lexeme, kind: :character, text: "喔", meanings: {"en" => "oh"}, readings: {"pinyin" => "ō"})

    get("/characters/#{CGI.escape("喔")}")

    expect(response.body).to(include(zhuci_entry_path("喔")))
  end

  describe "the reading line under an example" do
    def character(text, pinyin, zhuyin)
      create(:lexeme, kind: :character, text:, readings: {"pinyin" => pinyin, "zhuyin" => zhuyin})
    end

    def example(zh)
      {"zh" => zh, "en" => "-", "note_en" => "-"}
    end

    def lines_of(text)
      get("/zhuci/#{CGI.escape(text)}")
      page = Nokogiri::HTML(response.body)
      page.css(".zy-line").map(&:text).zip(page.css(".py-line").map(&:text))
    end

    before do
      {
        "蛤" => %w[gé ㄍㄜˊ],
        "咧" => %w[liě ㄌㄧㄝˇ],
        "耶" => %w[yé ㄧㄝˊ],
        "喔" => %w[ō ㄛ],
        "欸" => %w[ǎi ㄞˇ],
        "你" => %w[nǐ ㄋㄧˇ],
        "他" => %w[tā ㄊㄚ],
        "是" => %w[shì ㄕˋ],
        "好" => %w[hǎo ㄏㄠˇ],
        "那" => %w[nà ㄋㄚˋ],
        "笑" => %w[xiào ㄒㄧㄠˋ]
      }.each { |text, (pinyin, zhuyin)| character(text, pinyin, zhuyin) }
      create(
        :lexeme,
        kind: :word,
        text: "咧嘴",
        readings: {"pinyin" => "liězuǐ", "zhuyin" => "ㄌㄧㄝˇ ㄗㄨㄟˇ"}
      )
      Huayu::TextAnalyzer.reset_vocabulary!
    end

    after { Huayu::TextAnalyzer.reset_vocabulary! }

    it "gives the particle the card's reading and leaves the rest of the sentence to the usual rule" do
      particle(
        "蛤",
        rank: 1,
        readings: {"pinyin" => "há", "zhuyin" => "ㄏㄚˊ"},
        examples: [example("蛤？是你？")]
      )
      particle(
        "耶",
        rank: 2,
        readings: {"pinyin" => "ye", "zhuyin" => "˙ㄧㄝ"},
        examples: [example("是你耶！")]
      )
      particle("喔", rank: 3, readings: {"pinyin" => "o", "zhuyin" => "˙ㄛ"}, examples: [example("好喔！")])
      particle(
        "欸",
        rank: 4,
        readings: {"pinyin" => "èi", "zhuyin" => "ㄟˋ"},
        examples: [example("欸，是你！")]
      )

      expect(lines_of("蛤")).to(eq([["ㄏㄚˊ ㄕˋ ㄋㄧˇ", "há shì nǐ"]]))
      expect(lines_of("耶")).to(eq([["ㄕˋ ㄋㄧˇ ˙ㄧㄝ", "shì nǐ ye"]]))
      expect(lines_of("喔")).to(eq([["ㄏㄠˇ ˙ㄛ", "hǎo o"]]))
      expect(lines_of("欸")).to(eq([["ㄟˋ ㄕˋ ㄋㄧˇ", "èi shì nǐ"]]))
    end

    it "keeps the dictionary reading where the same character is not the particle" do
      particle(
        "咧",
        rank: 1,
        readings: {"pinyin" => "lie", "zhuyin" => "˙ㄌㄧㄝ"},
        variants: [{"text" => "哩", "zhuyin" => "˙ㄌㄧ", "pinyin" => "li", "write" => false, "chat" => true}],
        examples: [example("他咧嘴笑，那你咧？"), example("那你哩？")]
      )

      expect(lines_of("咧")).to(
        eq(
          [
            [
              "ㄊㄚ ㄌㄧㄝˊˇ ㄗㄨㄟˇ ㄒㄧㄠˋ ㄋㄚˋ ㄋㄧˇ ˙ㄌㄧㄝ",
              "tā liéˇzuǐ xiào nà nǐ lie"
            ],
            ["ㄋㄚˋ ㄋㄧˇ ˙ㄌㄧ", "nà nǐ li"]
          ]
        )
      )
    end
  end

  it "puts an example marked first at the head of its use and one marked last at its end" do
    particle(
      "咧",
      rank: 1,
      senses: [sense("lie_scoff", "Scoffing", "as if"), sense("lie_wh", "Puzzled", "why")],
      examples: [
        {"zh" => "第一句咧！", "sense" => "lie_scoff", "en" => "-", "note_en" => "-", "place" => "last"},
        {"zh" => "第二句咧！", "sense" => "lie_scoff", "en" => "-", "note_en" => "-"},
        {"zh" => "為什麼咧？", "sense" => "lie_wh", "en" => "-", "note_en" => "-"},
        {"zh" => "才怪咧！", "sense" => "lie_scoff", "en" => "-", "note_en" => "-", "place" => "first"}
      ]
    )

    get("/zhuci/#{CGI.escape("咧")}")

    body = response.body
    order = %w[才怪咧！ 第二句咧！ 第一句咧！ 為什麼咧？].map { |text| body.index(text) }
    expect(order).to(eq(order.sort))
  end
end
