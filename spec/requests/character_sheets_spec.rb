# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Level character table", :no_auth do
  let(:ready_files) { {"zhuyin" => "ab/one.pdf", "pinyin" => "cd/two.pdf"} }

  before do
    ContentCache.clear
    allow(Huayu::CharacterSheet::DATA).to(
      receive(:value).and_return(
        {
          "levels" => {"1" => {"excluded" => []}},
          "signs" => [],
          "useful_phonetics" => [],
          "sentences" => {},
          "bridges" => {"你" => {"ja" => {"form" => "常用外", "note" => "〘你〙→あなた"}}}
        }
      )
    )
    allow(Huayu::CharacterSheet::SCHOOL_LEVELS).to(
      receive(:value).and_return([{"traditional" => "你好", "level" => "基礎-第1級", "source" => "word"}])
    )
    allow(Huayu::CharacterSheet::EVERYDAY).to(receive(:value).and_return([]))
    allow(Huayu::TaiwanPhrases).to(receive(:patterns).and_return([]))
    allow(Huayu::TaiwanNotices).to(receive(:all).and_return([]))
    ni = create(
      :lexeme,
      kind: :character,
      text: "你",
      readings: {"zhuyin" => "ㄋㄧˇ", "pinyin" => "nǐ"},
      meanings: {"ru" => "ты"},
      data: {"freq_rank" => 10, "cangjie" => "onf"}
    )
    hao = create(
      :lexeme,
      kind: :character,
      text: "好",
      readings: {"zhuyin" => "ㄏㄠˇ", "pinyin" => "hǎo"},
      data: {"freq_rank" => 20}
    )
    greeting = create(
      :lexeme,
      kind: :word,
      text: "你好",
      readings: {"zhuyin" => "ㄋㄧˇ ㄏㄠˇ", "pinyin" => "nǐ hǎo"},
      meanings: {"ru" => "здравствуйте"},
      data: {"tbcl_grade" => 1}
    )
    LexemeLink.create!(parent: greeting, child: ni, position: 0)
    LexemeLink.create!(parent: greeting, child: hao, position: 1)
  end

  it "shows a guest the level's characters with readings, meanings and example words, ready for a shared cache" do
    get("/ru/tbcl/1/characters")

    expect(response).to(have_http_status(:ok))
    expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))
    expect(response.body).to(
      include(
        "ㄋㄧˇ",
        "ты",
        "здравствуйте",
        "sheet-cj-key\">O<",
        "tone-base",
        "@page { size: A4 landscape"
      )
    )
    expect(response.body.index(">你<")).to(be < response.body.index(">好<"))
  end

  it "shows the column that starts from the reader's own language only where it exists" do
    get("/ja/tbcl/1/characters")
    expect(response.body).to(include("日本の漢字", "常用外", "show-bridge"))

    get("/ru/tbcl/1/characters")
    expect(response.body).not_to(include("sheet-bridge"))
  end

  it "speaks of characters for daily life only where the table has them" do
    get("/en/tbcl/1/characters")

    expect(response.body).to(include("every character in TBCL grade 1 words."))
    expect(response.body).not_to(include("plus the ones you need most"))
  end

  it "links the table from the level's word list" do
    get("/ru/tbcl/1")

    expect(response.body).to(include("/ru/tbcl/1/characters"))
  end

  it "switches between every level that has a table, marking the open one and leaving the switch off the paper" do
    levels = Huayu::CharacterSheet::DATA.value.merge("levels" => {"1" => {"excluded" => []}, "3" => {"excluded" => []}})
    allow(Huayu::CharacterSheet::DATA).to(receive(:value).and_return(levels))

    get("/ru/tbcl/1/characters")

    switch = Nokogiri::HTML(response.body).at_css(
      "header nav[aria-label='#{I18n.t("words.school_levels", locale: :ru)}']"
    )
    expect(switch.css("a").pluck("href")).to(eq(["/ru/tbcl/1/characters", "/ru/tbcl/3/characters"]))
    expect(switch.css("a[aria-current='page']").pluck("href")).to(eq(["/ru/tbcl/1/characters"]))
    expect(switch["class"]).to(include("print:hidden"))
    expect(response.body).to(include(I18n.t("character_sheet.print", locale: :ru)))
  end

  it "opens with the radical and the sentence shown, as the ready files are printed" do
    get("/ru/tbcl/1/characters")

    page = Nokogiri::HTML5(response.body)
    expect(page.css("[data-character-sheet-target='column'][checked]").pluck("value")).to(eq(%w[radical sentence]))
    expect(page.at_css(".char-sheet")["class"]).to(include("show-radical", "show-sentence"))
    expect(page.at_css(".char-sheet")["data-character-sheet-ready-value"]).to(eq(%w[radical sentence].to_json))
  end

  it "offers only printing where no file was built" do
    allow(Huayu::CharacterSheetPdfs::DATA).to(receive(:value).and_return({}))

    get("/ru/tbcl/1/characters")

    page = Nokogiri::HTML5(response.body)
    expect(page.at_css("[data-character-sheet-target='download']")).to(be_nil)
    expect(page.at_css("[data-character-sheet-target='print']")["hidden"]).to(be_nil)
  end

  it "hands the page both ready files of its level and language, the same for every reader" do
    files = ready_files.transform_values { |file| {"file" => file} }
    allow(Huayu::CharacterSheetPdfs::DATA).to(receive(:value).and_return({"1" => {"ru" => files}}))

    pages = %w[zhuyin pinyin].map do |readings|
      cookies[:readings] = readings
      get("/ru/tbcl/1/characters")
      Nokogiri::HTML5(response.body)
    end

    pages.each do |page|
      addresses = JSON.parse(page.at_css(".char-sheet")["data-character-sheet-pdfs-value"])
      expect(addresses).to(eq(ready_files.keys.index_with { |readings| "/ru/downloads/characters/1/#{readings}" }))
      expect(page.to_html).not_to(include("one.pdf", "two.pdf"))
      link = page.at_css("a[data-character-sheet-target='download']")
      expect(link.text.strip).to(eq(I18n.t("character_sheet.download", locale: :ru)))
    end
  end

  it "shows a changed meaning at once, past the kept copy of the table" do
    get("/ru/tbcl/1/characters")
    expect(response.body).to(include("здравствуйте"))

    changed = Huayu::CharacterSheet::DATA.value.merge("word_meanings" => {"你好" => {"ru" => "привет"}})
    allow(Huayu::CharacterSheet::DATA).to(receive(:value).and_return(changed))
    get("/ru/tbcl/1/characters")

    expect(response.body).to(include("привет"))
    expect(response.body).not_to(include("здравствуйте"))
  end

  it "sets each pinyin syllable under its own zhuyin syllable" do
    get("/ru/tbcl/1/characters")

    syllables = Nokogiri::HTML5(response.body).at_css(".sheet-readings").css(".sheet-syllable").map { |pair|
      [pair.at_css(".zhuyin").children.first.text, pair.at_css(".pinyin").children.first.text]
    }
    expect(syllables).to(eq([["ㄋㄧˊ", "ní"], ["ㄏㄠˇ", "hǎo"]]))
    expect(Nokogiri::HTML5(response.body).css(".sheet-readings .zhuyin .tone-base").map(&:text)).to(eq(["ˇ", "ˇ"]))
    expect(Nokogiri::HTML5(response.body).css(".sheet-readings .pinyin .tone-base")).to(be_empty)
  end

  it "sends the first rows at once and the rest in parts, together the whole table" do
    stub_const("CharacterSheetsController::FIRST_ROWS", 1)

    get("/ru/tbcl/1/characters")
    page = Nokogiri::HTML5(response.body)
    expect(page.css(".sheet-char").map(&:text)).to(eq(["你"]))
    expect(page.at_css(".char-sheet")["data-character-sheet-parts-value"]).to(eq("1"))
    expect(page.at_css("[data-character-sheet-target='rest'] a")["href"]).to(eq("/ru/tbcl/1/characters?all=1"))

    get("/ru/tbcl/1/characters/rows/1")
    expect(response.body).to(start_with("<tbody").and(include(">好<")))
    expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))

    get("/ru/tbcl/1/characters/rows/2")
    expect(response).to(have_http_status(:not_found))

    get("/ru/tbcl/1/characters?all=1")
    page = Nokogiri::HTML5(response.body)
    expect(page.css(".sheet-char").map(&:text)).to(eq(%w[你 好]))
    expect(page.at_css("[data-character-sheet-target='rest']")).to(be_nil)
  end

  it "answers not found for a level without a table" do
    get("/ru/tbcl/2/characters")

    expect(response).to(have_http_status(:not_found))
  end

  it "carries the name and the address of the site for the printed pages" do
    get("/ru/tbcl/1/characters")

    page = Nokogiri::HTML(response.body)
    expect(page.at_css(".print-mark-fixed a").text).to(start_with("TaiwanCards · "))
    expect(page.at_css("tfoot.print-mark-space")).to(be_present)
  end

  it "renders every interface language" do
    Locales::ALL.each do |locale|
      get("/#{locale}/tbcl/1/characters")

      expect(response).to(have_http_status(:ok), locale)
      expect(response.body).not_to(include("translation missing"), locale)
    end
  end
end
