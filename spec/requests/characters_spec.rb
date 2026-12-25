# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Characters" do
  let!(:zhang) do
    create(
      :lexeme,
      :character,
      text: "長",
      readings: {"pinyin" => "zhǎng", "zhuyin" => "ㄓㄤˇ"},
      meanings: {"en" => "long; to grow"},
      data: {
        "moe_index" => 42,
        "radical" => "長",
        "readings" => [
          {"pinyin" => "zhǎng", "zhuyin" => "ㄓㄤˇ"},
          {"pinyin" => "cháng", "zhuyin" => "ㄔㄤˊ"}
        ]
      }
    )
  end

  it "offers pronunciation practice from the character page" do
    get(character_path(text: "長", locale: :en))
    expect(response.body).to(include("/en/pronunciation?lexeme_id=#{zhang.id}"))
  end

  it "keeps the practice link off the page a guest sees", :no_auth do
    get(character_path(text: "長", locale: :en))
    expect(response.body).not_to(include("pronunciation?lexeme_id="))
  end

  it "shows a character the stroke-order file does not hold without the animation" do
    allow(Huayu::StrokeData).to(receive_messages(has?: false, count: nil))

    get(character_path(text: "長", locale: :en))

    expect(response).to(have_http_status(:ok))
    expect(response.body).not_to(include("data-controller=\"hanzi-writer\""))
  end

  it "shows the animation and the dictionary count when the two counts differ" do
    allow(Huayu::StrokeData).to(receive_messages(has?: true, count: 7))
    allow(Huayu::CnsStrokes).to(receive(:count).and_return(8))

    get(character_path(text: "長", locale: :en))

    expect(response.body).to(include("data-controller=\"hanzi-writer\""))
    expect(response.body).to(
      include(I18n.t("characters.strokes", count: 7), I18n.t("characters.indexed_strokes", count: 8))
    )
  end

  it "versions the stroke-data address by the content of the stroke file" do
    allow(Huayu::StrokeData).to(receive_messages(has?: true, count: 8, version: "0a1b2c3d"))

    get(character_path(text: "長", locale: :en))

    expect(response.body).to(include("data-hanzi-writer-url-value=\"/characters/%E9%95%B7/strokes?v=0a1b2c3d\""))
  end

  it "links the level character tables from the character list" do
    allow(Huayu::CharacterSheet::DATA).to(receive(:value).and_return({"levels" => {"2" => {}, "1" => {}}}))

    get("/characters")

    link = Nokogiri::HTML(response.body).at_css("header a[href='#{tbcl_characters_path(id: 1)}']")
    expect(link.text.strip).to(eq(I18n.t("nav.menu.items.character_sheets")))
  end

  it "lists characters and filters by radical" do
    get("/characters")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("長"))

    get("/characters", params: {radical: "長"})
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("長"))
  end

  it "shows a character with its readings and linked words grouped by reading" do
    dianzhang = create(:lexeme, text: "店長", meanings: {"en" => "store manager"})
    yanchang = create(:lexeme, text: "延長", meanings: {"en" => "to extend"})
    LexemeLink.create!(parent: dianzhang, child: zhang, position: 1, reading: "zhǎng")
    LexemeLink.create!(parent: yanchang, child: zhang, position: 1, reading: "cháng")

    get("/characters/#{CGI.escape("長")}")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("ㄓㄤˇ", "ㄔㄤˊ", "店", "延"))
  end

  it "shows each linked word with its own reading, not just the character text" do
    dianzhang = create(
      :lexeme,
      text: "店長",
      readings: {"pinyin" => "diànzhǎng", "zhuyin" => "ㄉㄧㄢˋ ㄓㄤˇ"},
      meanings: {"en" => "store manager"}
    )
    LexemeLink.create!(parent: dianzhang, child: zhang, position: 1, reading: "zhǎng")

    get("/characters/#{CGI.escape("長")}")

    expect(response.body).to(include("ㄉㄧㄢˋ ㄓㄤˇ"))
    expect(response.body).to(include("store manager"))
  end

  it "orders a character's readings with the most-used one first" do
    create(:lexeme, text: "延長", data: {"freq_rank" => 400}).then do |w|
      LexemeLink.create!(parent: w, child: zhang, position: 1, reading: "cháng")
    end

    3.times do |index|
      create(:lexeme, text: "成長#{index}", data: {"freq_rank" => 10 + index}).then do |w|
        LexemeLink.create!(parent: w, child: zhang, position: 1, reading: "zhǎng")
      end
    end

    Huayu::ReadingRank.new(overrides: {}).order(zhang.reload).then do |ordered|
      expect(ordered.first["zhuyin"]).to(eq("ㄓㄤˇ"))
    end
  end

  it "shows a character that has only Ministry strokes, with the animation and the quiz" do
    create(
      :lexeme,
      :character,
      text: "𥑮",
      readings: {},
      meanings: {},
      sources: ["MOE 筆順"],
      data: {"moe_index" => 6062, "char_set" => "補遺"}
    )
    allow(Huayu::StrokeData).to(receive(:has?).and_call_original)
    allow(Huayu::StrokeData).to(receive(:has?).with("𥑮").and_return(true))
    allow(Huayu::StrokeData).to(receive(:count).and_call_original)
    allow(Huayu::StrokeData).to(receive(:count).with("𥑮").and_return(14))

    get(character_path(text: "𥑮", locale: :en))

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(
      include(
        "data-controller=\"hanzi-writer\"",
        "data-action=\"hanzi-writer#quiz\"",
        I18n.t("characters.strokes", count: 14)
      )
    )
  end
end
