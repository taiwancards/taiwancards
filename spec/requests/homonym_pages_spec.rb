# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Homonym entries on the curated pages" do
  let(:path) { Rails.root.join("tmp/homonym_pages_spec_#{SecureRandom.hex(4)}.json") }

  after { path.delete if path.exist? }

  def dictionary_word(text, gloss)
    create(
      :lexeme,
      kind: :word,
      text:,
      readings: {"pinyin" => "cèshì", "zhuyin" => "ㄘㄜˋ ㄕˋ"},
      meanings: {"en" => gloss},
      sources: ["TBCL 4"]
    )
  end

  def import(importer, entries)
    path.write(entries.to_json)
    importer.new(path:).call
  end

  def entry(text, gloss, extra = {})
    {
      "text" => text,
      "pinyin" => "Cèshì",
      "en" => gloss,
      "origin" => "taiwanese-mandarin",
      "register" => "neutral",
      "homonym" => true
    }.merge(extra)
  end

  def dictionary_page(text)
    get(dict_entry_path(text:))
    expect(response).to(have_http_status(:ok))
    response.body
  end

  def expect_dictionary_side(text, dictionary_gloss, page_gloss)
    body = dictionary_page(text)
    headline = Nokogiri::HTML(body).at("p.text-base")

    expect(headline.text).to(eq(dictionary_gloss))
    expect(body).to(include(I18n.t("words.page_use"), page_gloss))
  end

  it "shows the page gloss on the everyday page and the dictionary gloss on the word's own page" do
    dictionary_word("幸福", "happiness")
    import(
      Huayu::TaiwanEverydayImporter,
      [entry("幸福", "Xingfu (MRT station)", "domain" => "transport", "marked" => true)]
    )

    get(everyday_path(area: "transport"))

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("Xingfu (MRT station)", "Cèshì"))
    expect(response.body).not_to(include("happiness"))
    expect_dictionary_side("幸福", "happiness", "Xingfu (MRT station)")
  end

  it "shows the page gloss on the metro map and the dictionary gloss on the word's own page" do
    dictionary_word("幸福", "happiness")
    import(
      Huayu::TaiwanEverydayImporter,
      [
        entry(
          "幸福",
          "Xingfu (MRT station)",
          "domain" => "transport",
          "lines" => {"環狀線" => 12},
          "lat" => 25.05,
          "lon" => 121.46
        )
      ]
    )

    get(metro_path)

    cards = JSON.parse(Nokogiri::HTML(response.body).at("[data-metro-map-cards-value]")["data-metro-map-cards-value"])
    expect(cards["幸福"]).to(include("meaning" => "Xingfu (MRT station)", "pinyin" => "Cèshì"))
    expect_dictionary_side("幸福", "happiness", "Xingfu (MRT station)")
  end

  it "shows the page gloss on the medicine page and the dictionary gloss on the word's own page" do
    dictionary_word("開刀", "to cut open")
    import(
      Huayu::MedicineImporter,
      [entry("開刀", "to have surgery", "category" => "treatment", "note_en" => "Colloquial.")]
    )

    get(medicine_path)

    expect(response.body).to(include("to have surgery", "Colloquial."))
    expect(response.body).not_to(include("to cut open"))
    expect_dictionary_side("開刀", "to cut open", "to have surgery")
  end

  it "shows the page gloss on the games page and the dictionary gloss on the word's own page" do
    dictionary_word("放槍", "to fire a gun")
    import(
      Huayu::GamesImporter,
      [
        entry(
          "放槍",
          "to deal in (discard the winning tile)",
          "game" => "mahjong",
          "category" => "call",
          "note_en" => "Mahjong slang."
        )
      ]
    )

    get(games_path)

    expect(response.body).to(include("to deal in (discard the winning tile)", "Mahjong slang."))
    expect(response.body).not_to(include("to fire a gun"))
    expect_dictionary_side("放槍", "to fire a gun", "to deal in (discard the winning tile)")
  end
end
