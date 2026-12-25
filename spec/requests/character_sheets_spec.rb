# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Level character table", :no_auth do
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
