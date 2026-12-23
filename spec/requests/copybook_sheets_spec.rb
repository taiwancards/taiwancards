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
    expect(page.css(".copy-trace.copy-glyph").size).to(eq(2 * CopybookHelper::TRACED))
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
    chars = ("一".."龥").first(Huayu::CopybookSheet::PER_SHEET + 1)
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
end
