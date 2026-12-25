# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Practice sheets" do
  let(:stored) { {strokes: ["M 1 1 L 2 2 Z", "M 3 3 L 4 4 Z"]}.to_json }

  before do
    ContentCache.clear
    allow(Huayu::StrokeData).to(receive(:has?) { |char| char != "学" })
    allow(Huayu::StrokeData).to(receive(:raw).and_return(stored))
    allow(Huayu::CharacterSheet).to(receive(:levels).and_return([]))
    create(:lexeme, kind: :character, text: "行", readings: {"zhuyin" => "ㄒㄧㄥˊ", "pinyin" => "xíng"})
    create(:lexeme, kind: :character, text: "不", readings: {"zhuyin" => "ㄅㄨˋ", "pinyin" => "bù"})
  end

  def page = Nokogiri::HTML(response.body)

  def models = page.css(".copy-model svg").pluck("aria-label")

  def sounds = page.css(".copy-row:first-child .copy-sound").map(&:text)

  it "asks a guest to sign in", :no_auth do
    get("/en/copybook/sheet")

    expect(response).to(redirect_to(login_path))
  end

  it "lays out typed characters with steps, tracing and empty squares, and names those without a stroke order" do
    get(copybook_sheet_path(text: "不行学"))

    expect(response).to(have_http_status(:ok))
    expect(models).to(eq(%w[不 行]))
    expect(sounds).to(eq(%w[ㄅㄨˋ ㄒㄧㄥˊ]))
    expect(page.css(".copy-step").size).to(eq(4))
    expect(page.css(".copy-trace.copy-glyph").size).to(eq(2 * Huayu::CopybookLayout.new.traced))
    expect(response.body).to(include("学", I18n.t("copybook.missing")))
  end

  it "reads a character as the word of the deck has it" do
    deck = Collection.create!(user: current_user, kind: :manual, name: "Bank")
    deck.add_lexeme(create(:lexeme, kind: :word, text: "銀行", readings: {"zhuyin" => "ㄧㄣˊ ㄏㄤˊ"}))

    get(copybook_sheet_path(from: "deck-#{deck.id}"))

    expect(models).to(eq(%w[銀 行]))
    expect(sounds).to(eq(%w[ㄧㄣˊ ㄏㄤˊ]))
  end

  it "splits a level into parts and never opens another learner's deck" do
    chars = ("一".."龥").first(Huayu::CopybookLayout.new.per_part + 1)
    allow_any_instance_of(Huayu::CharacterSheet).to(receive(:characters).and_return(chars))
    foreign = Collection.create!(user: create(:user), kind: :manual, name: "Hidden")
    foreign.add_lexeme(create(:lexeme, kind: :word, text: "銀行", readings: {"zhuyin" => "ㄧㄣˊ ㄏㄤˊ"}))

    get(copybook_sheet_path(from: "deck-#{foreign.id}", part: 2))

    expect(models).to(eq([chars.last]))
  end

  it "opens the first part when the part is not a number" do
    get(copybook_sheet_path(text: "不行", part: ["1"]))

    expect(response).to(have_http_status(:ok))
  end

  it "says so when nothing can be printed" do
    get(copybook_sheet_path(text: "abc"))

    expect(response.body).to(include(I18n.t("copybook.empty")))
  end

  it "keeps the school sheet as it was: six columns, eleven rows, the same squares filled" do
    get(copybook_sheet_path(text: "不行"))

    columns = page.css(".copy-page .copy-column")
    expect(page.css(".copy-page").size).to(eq(1))
    expect(columns.size).to(eq(6))
    expect(columns.map { |column| column.css(".copy-row").size }.uniq).to(eq([11]))
    expect(columns.map { |column| column.css(".copy-cell .copy-glyph").size }).to(eq([4, 4, 0, 0, 0, 0]))
    expect(columns.map { |column| column.css(".copy-side .copy-sound").size }).to(eq([4, 4, 0, 0, 0, 0]))
  end

  it "draws the guide lines as pictures and a line to measure on every page" do
    get(copybook_sheet_path(from: "level-1", text: "不行", cell: 80, traced: 5))

    expect(page.css("symbol#copy-guide-80 line").size).to(eq(2))
    expect(page.css(".copy-square use[href='#copy-guide-80']").size).to(eq(12))
    expect(page.css(".copy-page").size).to(eq(2))
    expect(page.css(".copy-page .copy-ruler").size).to(eq(2))
  end

  it "prints clerical and seal characters from the whole font without a word about stroke order" do
    skip("the font is not registered") if Huayu::Calligraphy.font("clerical").nil?
    use_calligraphy(calligraphy_fixture)

    get(copybook_sheet_path(text: "不行", script: "clerical"))

    expect(page.css(".copy-font").first.text).to(eq("不"))
    expect(page.css(".copy-step, .copy-steps, .copy-page .copy-glyph")).to(be_empty)
    expect(page.at_css(".copy-foot").text).to(include("A modern clerical font", "教育部隸書"))
    expect(page.at_css(".copy-page").text).not_to(include("筆順", "畫"))
    expect(page.at_css(".copy-sheet")["data-print-font-value"]).to(eq("TW MOE Li"))
    expect(response.body).to(include("font-display:block"))
  end

  it "does not ask for a font on a sheet in regular script" do
    get(copybook_sheet_path(text: "不行"))

    expect(response.body).not_to(include("moe-li", "chongxi"))
  end

  it "says which character the seal font lacks" do
    skip("the font is not registered") if Huayu::Calligraphy.font("seal").nil?
    use_calligraphy(calligraphy_fixture)

    get(copybook_sheet_path(text: "不彞", script: "seal"))

    expect(page.css(".copy-model .copy-font").map(&:text)).to(eq(%w[不]))
    expect(response.body).to(include(I18n.t("copybook.missing")))
  end

  it "prints the contest sheet plain and says it is for practice at home" do
    get(copybook_sheet_path(text: "不行", preset: "contest_school"))

    expect(page.css("symbol line")).to(be_empty)
    expect(page.at_css("symbol rect")["stroke"]).to(eq("#000"))
    expect(page.at_css(".copy-foot").text).to(include(I18n.t("copybook.contest_note")))
  end

  it "signs every page with the name and the address of the site" do
    chars = ("一".."龥").first(Huayu::CopybookLayout.new.per_page + 1).join
    get(copybook_sheet_path(text: chars))

    pages = page.css(".copy-page")
    expect(pages.size).to(eq(2))
    expect(pages.map { |sheet| sheet.css("> .print-mark a").size }).to(eq([1, 1]))
    expect(page.at_css(".print-mark a").text).to(start_with("TaiwanCards · "))
  end

  it "prints one row of every size and a page with the line alone" do
    get(copybook_sheet_path(preset: "sizes"))
    expect(page.css(".copy-size").map(&:text)).to(eq(Huayu::CopybookLayout::SIZES.map { |size| "#{size} mm" }))

    get(copybook_sheet_path(preset: "ruler"))
    expect(page.css(".copy-page").size).to(eq(1))
    expect(page.css(".copy-ruler").size).to(eq(1))
    expect(page.css(".copy-cell, .copy-square")).to(be_empty)
  end

  it "keeps the settings when it moves to another part and takes junk for the default" do
    chars = ("一".."龥").first(70).join
    get(copybook_sheet_path(text: chars, cell: 70, grid: "mi", traced: ["x"], gray: "pink"))

    links = page.css("nav[aria-label='#{I18n.t("copybook.parts")}'] a").pluck("href")
    expect(links.last).to(include("cell=70", "grid=mi", "part=3"))
    expect(links.last).not_to(include("gray", "traced"))
  end
end
