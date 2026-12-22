# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseCast do
  syllable = /\A˙?[ㄅ-ㄯㆠ-ㆿ]+[ˊˇˋ]?\z/

  before do
    Huayu::CourseLessons.reset!
    described_class.reset!
  end

  let(:lessons) { Huayu::CourseLessons.lessons }
  let(:speakers) { lessons.flat_map { |lesson| lesson.lines.map(&:who) }.compact_blank.uniq }
  let(:learner) { speakers.select { |who| Huayu::CourseLessons.speaker(who)&.learner? } }

  it "reads every speaker of the course, one zhuyin syllable to a character" do
    expect(speakers.size).to(eq(72))
    speakers.each do |who|
      member = described_class.find(who)
      expect(member).to(be_present, who)
      expect(member.zhuyin.to_s.split).to(all(match(syllable)), who)
      expect(member.zhuyin.to_s.split.size).to(eq(who.scan(/\p{Han}/).size), who)
      expect(member.pinyin).to(be_present, who)
    end

    expect(described_class.speakers.keys).to(match_array(speakers))
  end

  it "introduces every speaker but the learner in all six languages, briefly" do
    (speakers - learner).each do |who|
      intros = described_class.find(who).intros
      expect(intros.keys).to(match_array(Locales::STORED), who)
      expect(intros.values).to(all(be_present), who)
      expect(intros.values).to(all(satisfy { |text| text.length <= 110 && !text.match?(/[{}]/) }), who)
    end

    expect(learner.flat_map { |who| described_class.find(who).intros.keys }).to(be_empty)
  end

  it "keeps the reading of a label equal to the reading of the same word in the lesson text" do
    vocabulary = lessons.flat_map(&:vocabulary).group_by(&:zh)
    checked = speakers.select { |who| vocabulary.key?(who) }
    expect(checked.size).to(be >= 10)
    checked.each do |who|
      member = described_class.find(who)
      word = vocabulary[who].first
      zhuyin, pinyin = member.said
      expect(zhuyin).to(eq(word.zhuyin), who)
      expect(pinyin.delete(" ").downcase).to(eq(word.pinyin.delete(" ").downcase), who)
    end
  end

  it "introduces each character once, in the lesson where they first speak" do
    introduced = lessons.flat_map { |lesson| described_class.newcomers(lesson).map { |who| [who, lesson.number] } }
    first = speakers.to_h { |who|
      [who, lessons.find { |lesson| lesson.lines.any? { |line| line.who == who } }.number]
    }

    expect(introduced.map(&:first)).to(match_array(speakers - learner))
    expect(introduced).to(all(satisfy { |who, number| first[who] == number }))
    expect(described_class.newcomers(Huayu::CourseLessons.find("classmates"))).to(eq(%w[由美 麥可]))
    expect(described_class.newcomers(Huayu::CourseLessons.find("what-is-this"))).to(be_empty)
  end

  describe "the forms of a cast member's name" do
    let(:names) { described_class.names.values }
    let(:texts) { lessons.flat_map(&:texts) }

    it "gives every form a Taiwan reading, one syllable to a character, and finds it in the course text" do
      expect(described_class.forms).to(
        include("林詩安", "詩安", "林冠宇", "吳家豪", "家豪", "豪哥", "阿翰", "Amy姐")
      )
      names.each do |name|
        han = name.text.scan(/\p{Han}/).size
        expect(name.zhuyin.to_s.split).to(all(match(syllable)), name.text)
        expect(name.zhuyin.to_s.split.size).to(eq(han), name.text)
        expect(name.pinyin.to_s.split.size).to(eq(han), name.text)
        expect(described_class.speakers).to(have_key(name.who), name.text)
        expect(texts.any? { |text| text.include?(name.text) }).to(be(true), name.text)
      end
    end

    it "reads a form that is also a label the way the label reads, and the readings a dictionary would miss" do
      names.select { |name| name.text == name.who }.each do |name|
        member = described_class.find(name.who)
        expect([name.zhuyin, name.pinyin]).to(eq([member.zhuyin, member.pinyin]), name.text)
      end

      readings = described_class.names.transform_values(&:zhuyin)
      expect(readings.values_at("吳家豪", "阿豪", "阿翰", "林冠宇")).to(
        eq(["ㄨˊ ㄐㄧㄚ ㄏㄠˊ", "ㄚ ㄏㄠˊ", "ㄚ ㄏㄢˋ", "ㄌㄧㄣˊ ㄍㄨㄢˋ ㄩˇ"])
      )
    end

    it "cuts a line into its text and its names, and reads a name with Latin letters in it" do
      pieces = described_class.pieces("你好你好！我叫林詩安，叫我安安就好。")
      amy = described_class.names.fetch("Amy姐")

      expect(pieces.map { |piece| piece.is_a?(String) ? piece : [piece.text, piece.who] }).to(
        eq(["你好你好！我叫", %w[林詩安 安安], "，叫我", %w[安安 安安], "就好。"])
      )
      expect([amy.reading(:zhuyin), amy.reading(:pinyin)]).to(eq(["Amy ㄐㄧㄝˇ", "Amy jiě"]))
    end

    it "reads a full name as one name of the member who also goes by its short form" do
      line = Huayu::CourseLessons.find("wedding-banquet").texts.find { |text| text.start_with?("黃柏翰") }
      row = Huayu::CourseText.new(analyzer: Huayu::TextAnalyzer.new(locale: :en)).token_map([line]).fetch(line)

      expect(row.grep(described_class::Name).map { |name| [name.text, name.who] }).to(
        eq([%w[黃柏翰 翰翰], %w[陳小雯 小雯]])
      )
      expect(described_class.names.fetch("許佩珊").who).to(eq("許主任"))
    end

    it "keeps every name of the cast whole in the lesson text, with no dictionary link" do
      texts = lessons.flat_map(&:texts).select { |text| text.match?(described_class.pattern) }.uniq
      rows = Huayu::CourseText.new(analyzer: Huayu::TextAnalyzer.new(locale: :en)).token_map(texts)

      expect(texts.size).to(be >= 40)
      rows.each do |text, row|
        found = row.grep(described_class::Name)
        expect(found.map(&:text)).to(eq(text.scan(described_class.pattern)), text)
        expect(found.map(&:lexeme)).to(all(be_nil), text)
        spelled = row.map { |token| token.is_a?(Huayu::CoursePersona::Slot) ? "" : token.text }.join
        expect(spelled).to(eq(Huayu::CoursePersona.pieces(text).grep(String).join), text)
      end
    end
  end

  describe "a name set apart by spaces" do
    let(:cast) do
      {
        "speakers" => {
          "王主任" => {
            "zhuyin" => "ㄨㄤˊ ㄓㄨˇ ㄖㄣˋ",
            "pinyin" => "wáng zhǔ rèn",
            "names" => [
              {"zh" => "王主任", "zhuyin" => "ㄨㄤˊ ㄓㄨˇ ㄖㄣˋ", "pinyin" => "wáng zhǔ rèn"},
              {"zh" => "王大同", "zhuyin" => "ㄨㄤˊ ㄉㄚˋ ㄊㄨㄥˊ", "pinyin" => "wáng dà tóng"}
            ]
          }
        }
      }
    end

    before { allow(described_class::DATA).to(receive(:value).and_return(cast)) }

    it "keeps the spaces on both sides of the name in the lesson text" do
      texts = {"○○公司 業務部主任 王大同　敬上" => " ", "王主任　王大同 您好" => "　"}
      rows = Huayu::CourseText.new(analyzer: Huayu::TextAnalyzer.new(locale: :en)).token_map(texts.keys)

      texts.each do |text, space|
        row = rows.fetch(text).map { |token| [token.kind, token.text] }
        expect(row.map(&:last).join).to(eq(text))
        expect(row[row.index([:name, "王大同"]) - 1]).to(eq([:literal, space]), text)
      end
    end
  end

  describe "the countries of the persona" do
    let(:rows) { Array(Huayu::CourseCountries::DATA.value) }

    it "reads every Mandarin country name the Taiwan way" do
      expect(rows.size).to(eq(199))
      rows.each do |row|
        expect(row["zhuyin"].to_s.split).to(all(match(syllable)), row["code"])
        expect(row["zhuyin"].to_s.split.size).to(eq(row["zh"].scan(/\p{Han}/).size), row["code"])
        expect(row["pinyin"]).to(match(/\A[\p{Ll}' ]+\z/), row["code"])
      end

      readings = rows.to_h { |row| [row["code"], [row["zhuyin"], row["pinyin"]]] }
      expect(readings.values_at("RU", "FR", "TW")).to(
        eq(
          [["ㄜˊ ㄌㄨㄛˊ ㄙ", "éluósī"], ["ㄈㄚˇ ㄍㄨㄛˊ", "fǎguó"], ["ㄊㄞˊ ㄨㄢ", "táiwān"]]
        )
      )
    end
  end
end
