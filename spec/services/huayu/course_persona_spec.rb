# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CoursePersona do
  it "splits a line into text and slots, marking a slot that opens a sentence" do
    pieces = described_class.pieces("{country:from}. А ты, {name}?")

    expect(pieces).to(
      eq(
        [
          described_class::Slot.new(name: "country", form: "from", opening: true),
          ". А ты, ",
          described_class::Slot.new(name: "name", form: nil, opening: false),
          "?"
        ]
      )
    )
    expect(described_class.pieces("Ну что? {name} пришёл.").first(2).last.opening).to(be(true))
  end

  it "leaves a line without placeholders whole" do
    expect(described_class.pieces("你好！")).to(eq(["你好！"]))
    expect(described_class.pieces("{unknown}")).to(eq(["{unknown}"]))
  end

  describe "the defaults" do
    let(:name) { described_class::Slot.new(name: "name", form: nil, opening: false) }
    let(:country) { described_class::Slot.new(name: "country", form: "in", opening: false) }
    let(:age) { described_class::Slot.new(name: "age", form: nil, opening: false) }

    it "fills every Mandarin slot on its own, the country by the interface language" do
      expect(described_class.fallback(name, "zh")).to(eq("小華"))
      expect(described_class.fallback(age, "zh")).to(eq("二十五"))
      expected = {en: "美國", ru: "俄羅斯", vi: "越南", de: "德國", id: "印尼", ja: "日本"}
      expect(expected.keys.to_h { |locale| [locale, described_class.fallback(country, "zh", locale:)] }).to(
        eq(expected)
      )
    end

    it "gives the readings of the Mandarin defaults" do
      expect(described_class.fallback_reading(name)).to(
        eq("zhuyin" => "ㄒㄧㄠˇ ㄏㄨㄚˊ", "pinyin" => "xiǎo huá")
      )
      expect(described_class.fallback_reading(age)).to(eq("zhuyin" => "ㄦˋ ㄕˊ ㄨˇ", "pinyin" => "èrshíwǔ"))
      expect(described_class.fallback_reading(country, locale: :ru)).to(
        eq("zhuyin" => "ㄜˊ ㄌㄨㄛˊ ㄙ", "pinyin" => "éluósī")
      )
    end

    it "writes the same defaults into plain text in every language, the name by each house rule" do
      text = {
        "en" => "{name}, {age}, {country}",
        "ru" => "{name}, {age}, {country:from}",
        "vi" => "{name}, {age}, {country}",
        "de" => "{name}, {age}, {country:to}",
        "ind" => "{name}, {age}, {country}",
        "ja" => "{name}、{age}、{country}"
      }
      plain = text.to_h do |lang, line|
        locale = Locales::KEYS.key(lang) || lang
        [lang, described_class.plain(line, lang, locale:)]
      end

      expect(plain).to(
        eq(
          "en" => "Xiaohua, 25, the United States",
          "ru" => "Щао-хуа, 25, из России",
          "vi" => "Tiểu Hoa, 25, Việt Nam",
          "de" => "Xiaohua, 25, nach Deutschland",
          "ind" => "Xiaohua, 25, Indonesia",
          "ja" => "小華、25、日本"
        )
      )
      expect(described_class.plain("我今年{age}歲，是{country}人。", "zh", locale: :de)).to(
        eq("我今年二十五歲，是德國人。")
      )
    end

    it "capitalizes a default that opens a sentence" do
      expect(described_class.plain("{country:from}. Да.", "ru", locale: :ru)).to(eq("Из России. Да."))
    end
  end
end
