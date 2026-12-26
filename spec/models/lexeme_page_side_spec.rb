# frozen_string_literal: true

require "rails_helper"

RSpec.describe Lexeme do
  def homonym
    create(
      :lexeme,
      text: "塑膠",
      readings: {"pinyin" => "sùjiāo"},
      meanings: {"en" => "plastic", "ru" => "пластик"},
      sources: ["TBCL 4", "Taiwan everyday"],
      data: {
        "domain" => "slang",
        "page" => {
          "source" => "Taiwan everyday",
          "meanings" => {"en" => "to be ignored", "ru" => "игнорить"},
          "readings" => {"pinyin" => "sù jiāo", "zhuyin" => "ㄙㄨˋ ㄐㄧㄠ"},
          "taiwan_only" => true,
          "register" => "casual",
          "origin" => "hokkien",
          "note" => {"en" => "Gen-Z slang.", "ru" => "Зумерское."}
        }
      }
    )
  end

  it "reads the page side of a homonym and the dictionary side through the usual readers" do
    word = homonym

    expect(word.meaning(:en)).to(eq("plastic"))
    expect(word.page_meaning(:en)).to(eq("to be ignored"))
    expect(word.page_meaning(:ru)).to(eq("игнорить"))
    expect(word.page_readings).to(eq("pinyin" => "sù jiāo", "zhuyin" => "ㄙㄨˋ ㄐㄧㄠ"))
    expect(word.page_note(:ru)).to(eq("Зумерское."))
    expect(word.note(:en)).to(be_nil)
    expect(word.page_taiwan_only?).to(be(true))
    expect(word.page_register).to(eq("casual"))
    expect(word.page_origin).to(eq("hokkien"))
    expect(word.page_source).to(eq("Taiwan everyday"))
    expect(word.page_side?).to(be(true))
    expect(word.page_headline?).to(be(false))
  end

  it "falls back to the lexeme's own values when there is no page side" do
    word = create(
      :lexeme,
      text: "捷運",
      readings: {"pinyin" => "jiéyùn"},
      meanings: {"en" => "metro"},
      sources: ["Taiwan everyday"],
      data: {
        "taiwan_only" => true,
        "register" => "neutral",
        "origin" => "abbreviation",
        "note" => {"en" => "Official."}
      }
    )

    expect(word.page_meaning(:en)).to(eq("metro"))
    expect(word.page_readings).to(eq("pinyin" => "jiéyùn"))
    expect(word.page_note(:en)).to(eq("Official."))
    expect(word.page_taiwan_only?).to(be(true))
    expect(word.page_origin).to(eq("abbreviation"))
    expect(word.page_source).to(be_nil)
    expect(word.page_headline?).to(be(true))
    expect(described_class.page_headlines).to(include(word))
  end

  it "tells a dictionary word by a graded source or by a sense" do
    graded = create(:lexeme, sources: ["TOCFL A1"])
    paged = create(:lexeme, sources: ["Taiwan everyday"])
    sensed = create(:lexeme, sources: ["Taiwan everyday"])
    sensed.senses.create!(position: 0, gloss_zh: "釋義。")

    expect([graded, paged, sensed].map(&:dictionary_word?)).to(eq([true, false, true]))
    expect(create(:lexeme, kind: :phrase, sources: ["TBCL 1"]).dictionary_word?).to(be(false))
  end

  it "finds a homonym by its page gloss as well as by its own" do
    word = homonym

    expect(described_class.matching("ignored")).to(include(word))
    expect(described_class.matching("plastic")).to(include(word))
    expect(word.search_text).to(include("ignored"))
  end

  it "orders and filters page values through one SQL expression" do
    word = homonym

    expect(described_class.where("#{Lexeme::PAGE_ORIGIN_SQL} = :origin", origin: "hokkien")).to(include(word))
    expect(described_class.with_page_side).to(include(word))
  end
end
