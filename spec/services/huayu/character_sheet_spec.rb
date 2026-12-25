# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CharacterSheet do
  let(:sheet_data) do
    {"levels" => {"1" => {"excluded" => excluded}}, "signs" => [], "useful_phonetics" => ["媽"], "sentences" => {}}
  end

  let(:excluded) { [] }
  let(:everyday) do
    [
      {"text" => "好吃", "tier" => 1, "register" => "neutral", "domain" => "food", "en" => "tasty"},
      {"text" => "好喝", "tier" => 1, "register" => "neutral", "domain" => "food", "en" => "tasty (drink)"}
    ]
  end

  def character(text, rank, **attributes)
    create(:lexeme, kind: :character, text:, **{data: {"freq_rank" => rank}}.deep_merge(attributes))
  end

  def word(text, zhuyin, pinyin, data = {}, meanings: {"en" => text, "ru" => "слово #{text}"})
    create(:lexeme, kind: :word, text:, readings: {"zhuyin" => zhuyin, "pinyin" => pinyin}, meanings:, data:)
  end

  def link(parent, *children)
    children.each_with_index { |child, position| LexemeLink.create!(parent:, child:, position:) }
  end

  before do
    stub_const("#{described_class}::SHARE", 0.5)
    allow(described_class::DATA).to(receive(:value).and_return(sheet_data))
    allow(described_class::EVERYDAY).to(receive(:value).and_return(everyday))
    allow(described_class::SCHOOL_LEVELS).to(
      receive(:value).and_return(
        %w[你好 媽].map { |text| {"traditional" => text, "level" => "基礎-第1級", "source" => "word"} }
      )
    )
    allow(described_class::COLLOQUIAL).to(receive(:value).and_return({}))
    allow(Huayu::TaiwanPhrases).to(receive(:patterns).and_return([]))
    allow(Huayu::TaiwanNotices).to(receive(:all).and_return([]))

    @ni = character(
      "你",
      10,
      readings: {"zhuyin" => "ㄋㄧˇ", "pinyin" => "nǐ"},
      meanings: {"en" => "you", "ru" => "ты"}
    )
    @hao = character("好", 20, readings: {"zhuyin" => "ㄏㄠˇ", "pinyin" => "hǎo"}, meanings: {"en" => "good"})
    @ma = character(
      "媽",
      25,
      readings: {"zhuyin" => "ㄇㄚ", "pinyin" => "mā"},
      meanings: {"ru" => "мама"},
      data: {"etymology" => {"type" => "pictophonetic", "semantic" => "女", "phonetic" => "馬"}}
    )
    character(
      "女",
      90,
      readings: {"zhuyin" => "ㄋㄩˇ", "pinyin" => "nǚ"},
      meanings: {"ru" => "женщина, девушка"}
    )
    character("馬", 95, readings: {"zhuyin" => "ㄇㄚˇ", "pinyin" => "mǎ"})
    @chi = character("吃", 30, readings: {"zhuyin" => "ㄔ", "pinyin" => "chī"})
    @he = character("喝", 35, readings: {"zhuyin" => "ㄏㄜ", "pinyin" => "hē"})
    character("水", 50)
    character("飯", 40)

    link(word("你好", "ㄋㄧˇ ㄏㄠˇ", "nǐ hǎo", {"tbcl_grade" => 1}), @ni, @hao)
    word("媽", "ㄇㄚ", "mā", {"tbcl_grade" => 1})
    word("吃飯", "ㄔ ㄈㄢˋ", "chī fàn", {"tocfl_level" => "Novice1"})
    word("喝水", "ㄏㄜ ㄕㄨㄟˇ", "hē shuǐ", {"tocfl_level" => "Novice1"})
  end

  it "takes every character of the level's words and admits the best supported everyday character up to the cap" do
    sheet = described_class.new(level: 1, locale: :ru)

    expect(sheet.core).to(contain_exactly("你", "好", "媽"))
    expect(sheet.additions).to(eq(["吃"]))
    expect(sheet.characters).to(eq(%w[你 好 媽 吃]))
  end

  context("when the level excludes a character") do
    let(:excluded) { ["吃"] }

    it "admits the next supported character in its place" do
      expect(described_class.new(level: 1, locale: :ru).additions).to(eq(["喝"]))
    end
  end

  it "builds its set from the words it is given" do
    sheet = described_class.new(
      level: 1,
      locale: :ru,
      list: [{"traditional" => "喝水", "level" => "基礎-第1級", "source" => "word"}]
    )

    expect(sheet.core).to(eq(%w[喝 水]))
  end

  it "shows example words as they are pronounced, with the dictionary tone kept beside the changed one" do
    row = described_class.new(level: 1, locale: :ru).rows.find { |found| found.text == "你" }
    example = row.main.words.sole

    expect(example.text).to(eq("你好"))
    expect(Huayu::SpokenTones.plain(example.zhuyin)).to(eq("ㄋㄧˊ ㄏㄠˇ"))
    expect(example.zhuyin).not_to(eq("ㄋㄧˊ ㄏㄠˇ"))
    expect(Huayu::SpokenTones.base(example.zhuyin)).to(eq("ㄋㄧˇ ㄏㄠˇ"))
    expect(row.main).to(have_attributes(zhuyin: "ㄋㄧˇ", meaning: "ты"))
    expect(row.source).to(eq(:tbcl))
  end

  it "names the phonetic only where it helps to read the character and the meaning part always" do
    rows = described_class.new(level: 1, locale: :ru).rows.index_by(&:text)

    expect(rows["媽"]).to(
      have_attributes(semantic: "女", semantic_meaning: "женщина", phonetic: "馬", phonetic_zhuyin: "ㄇㄚˇ")
    )
    expect(rows["吃"]).to(have_attributes(phonetic: nil, source: :life))
  end

  it "reads a sound part with its full tone when the light one comes first" do
    Lexeme.find_by!(kind: :character, text: "馬").update!(
      readings: {"zhuyin" => "˙ㄇㄚ", "pinyin" => "ma"},
      data: {"readings" => [{"zhuyin" => "˙ㄇㄚ", "pinyin" => "ma"}, {"zhuyin" => "ㄇㄚˇ", "pinyin" => "mǎ"}]}
    )

    row = described_class.new(level: 1, locale: :ru).rows.find { |found| found.text == "媽" }

    expect(row.phonetic_zhuyin).to(eq("ㄇㄚˇ"))
  end

  it "gives the reader's own form and note only in an edition that has them" do
    sheet_data["bridges"] = {"你" => {"vi" => {"form" => "nễ", "note" => "你 = bạn"}}}
    bridges = %i[vi ru].to_h { |locale|
      [locale, described_class.new(level: 1, locale:).rows.find { |found| found.text == "你" }.bridge]
    }

    expect(bridges[:vi]).to(have_attributes(form: "nễ", note: "你 = bạn"))
    expect(bridges[:ru]).to(be_nil)
  end

  it "leaves the meaning empty in a language that has none instead of borrowing another" do
    row = described_class.new(level: 1, locale: :ru).rows.find { |found| found.text == "好" }

    expect(row.main.meaning).to(be_nil)
  end

  it "uses the reviewed sentence chosen for a character" do
    sentence = create(:lexeme, :sentence, text: "你好嗎？", meanings: {"ru" => "Как дела?"})
    sheet_data["sentences"] = {"你" => sentence.text, "好" => nil}

    rows = described_class.new(level: 1, locale: :ru).rows.index_by(&:text)

    expect(rows["你"].sentence).to(have_attributes(text: "你好嗎？", meaning: "Как дела?"))
    expect(rows["好"].sentence).to(be_nil)
  end

  it "shows every reading a learner meets, the level's own reading first, each with its own words" do
    long = character(
      "長",
      15,
      readings: {"zhuyin" => "ㄓㄤˇ", "pinyin" => "zhǎng"},
      meanings: {"ru" => "длинный"},
      data: {
        "readings" => [{"zhuyin" => "ㄓㄤˇ", "pinyin" => "zhǎng"}, {"zhuyin" => "ㄔㄤˊ", "pinyin" => "cháng"}]
      }
    )
    child = character(
      "子",
      16,
      readings: {"zhuyin" => "ㄗˇ", "pinyin" => "zǐ"},
      data: {"readings" => [{"zhuyin" => "ㄗˇ", "pinyin" => "zǐ"}, {"zhuyin" => "˙ㄗ", "pinyin" => "zi"}]}
    )
    link(word("長短", "ㄔㄤˊ ㄉㄨㄢˇ", "chángduǎn", {"tbcl_grade" => 1}), long)
    link(word("長大", "ㄓㄤˇ ㄉㄚˋ", "zhǎngdà", {"tbcl_grade" => 1}), long)
    link(word("孩子", "ㄏㄞˊ ˙ㄗ", "háizi", {"tbcl_grade" => 1}), child)
    list = [
      {"traditional" => "長", "level" => "基礎-第1級", "source" => "word", "pinyin" => "cháng"},
      {"traditional" => "長", "level" => "基礎-第2級", "source" => "word", "pinyin" => "zhǎng"},
      {"traditional" => "孩子", "level" => "基礎-第1級", "source" => "word"}
    ]

    rows = described_class.new(level: 1, locale: :ru, list:).rows.index_by(&:text)

    expect(rows["長"].readings.map { |reading| [reading.zhuyin, reading.words.map(&:text)] }).to(
      eq([["ㄔㄤˊ", ["長短"]], ["ㄓㄤˇ", ["長大"]]])
    )
    expect(rows["子"].readings.map { |reading| [reading.zhuyin, reading.words.map(&:text)] }).to(
      eq([["ㄗˇ", ["孩子"]]])
    )
  end

  it "takes a reviewed piece of the character's sentence, read as spoken, when no word shows it" do
    character(
      "嗎",
      12,
      readings: {"zhuyin" => "˙ㄇㄚ", "pinyin" => "ma"},
      meanings: {"ru" => "вопросительная частица"}
    )
    sentence = create(:lexeme, :sentence, text: "你好嗎？", meanings: {"ru" => "Как дела?"})
    sheet_data["sentences"] = {"嗎" => sentence.text}
    sheet_data["fragments"] = {"嗎" => "好嗎"}

    sheet = described_class.new(
      level: 1,
      locale: :ru,
      list: [{"traditional" => "嗎", "level" => "基礎-第1級", "source" => "hanzi"}]
    )
    piece = sheet.rows.sole.main.words.sole

    expect(piece.text).to(eq("好嗎"))
    expect(Huayu::SpokenTones.plain(piece.zhuyin)).to(eq("ㄏㄠˇ ˙ㄇㄚ"))
  end

  it "lists every Ministry reading and names a literary or surname reading that has no everyday word" do
    character(
      "過",
      18,
      readings: {"zhuyin" => "ㄍㄨㄛˋ", "pinyin" => "guò"},
      meanings: {"ru" => "проходить"}
    )
    link(
      word("不過", "ㄅㄨˋ ㄍㄨㄛˋ", "búguò", {"tbcl_grade" => 1}),
      Lexeme.find_by(kind: :character, text: "過")
    )
    sheet_data["readings"] = {
      "過" => [
        {"zhuyin" => "ㄍㄨㄛ", "pinyin" => "guō", "words" => []},
        {"zhuyin" => "ㄍㄨㄛˋ", "pinyin" => "guò", "words" => []}
      ]
    }
    sheet_data["reading_notes"] = {"過" => {"ㄍㄨㄛ" => {"label" => "surname", "definition" => "姓。"}}}
    list = [{"traditional" => "過", "level" => "基礎-第1級", "source" => "hanzi"}]

    row = described_class.new(level: 1, locale: :ru, list:).rows.sole

    expect(row.readings.map(&:zhuyin)).to(eq(%w[ㄍㄨㄛˋ ㄍㄨㄛ]))
    expect(row.main.words.map(&:text)).to(eq(["不過"]))
    expect(row.more.sole.note).to(have_attributes(label: "surname", definition: "姓。"))
  end

  describe "a gloss that keeps a sense of another reading" do
    def meaning_of(text, zhuyin, pinyin, readings, meaning, locale: :de)
      chars = text.chars.zip(readings).map { |char, known|
        character(
          char,
          60,
          readings: {"zhuyin" => known.first},
          data: {"readings" => known.map { |reading| {"zhuyin" => reading} }}
        )
      }
      link(word(text, zhuyin, pinyin, {"tbcl_grade" => 1}, meanings: {locale.to_s => meaning}), *chars)
      list = [{"traditional" => text.first, "level" => "基礎-第1級", "source" => "hanzi"}]
      sheet_data["example_words"] = {text.first => [text]}
      described_class.new(level: 1, locale:, list:).rows.sole.readings.flat_map(&:words).sole.meaning
    end

    it "prints only the sense of the reading that is shown" do
      readings = [%w[ㄓㄠ ㄔㄠˊ], %w[ㄧㄤˊ]]

      expect(
        meaning_of(
          "朝陽",
          "ㄓㄠ ㄧㄤˊ",
          "zhāoyáng",
          readings,
          "Morgensonne; (cháoyáng) der Sonne zugewandt; Sonne"
        )
      )
        .to(eq("Morgensonne; Sonne"))
    end

    it "keeps a sense marked with the reading that is shown" do
      readings = [%w[ㄓㄠ ㄔㄠˊ], %w[ㄧㄤˊ]]

      expect(
        meaning_of("朝陽", "ㄔㄠˊ ㄧㄤˊ", "cháoyáng", readings, "(cháoyáng) der Sonne zugewandt")
      )
        .to(eq("(cháoyáng) der Sonne zugewandt"))
    end

    it "does not take a word in brackets for a reading the characters do not have" do
      gloss = "đỉnh; (toán) điểm cực đại"

      expect(Huayu::Zhuyin.from_pinyin("toán").split.size).to(eq(2))
      expect(
        meaning_of(
          "頂點",
          "ㄉㄧㄥˇ ㄉㄧㄢˇ",
          "dǐngdiǎn",
          [%w[ㄉㄧㄥˇ], %w[ㄉㄧㄢˇ]],
          gloss,
          locale: :vi
        )
      )
        .to(eq(gloss))
    end
  end

  it "leaves the characters of the earlier levels out of a later level" do
    list = [["你好", 1], ["好水", 2]].map { |text, level|
      {"traditional" => text, "level" => "基礎-第#{level}級", "source" => "word"}
    }

    expect(described_class.new(level: 2, locale: :ru, list:).core).to(eq(["水"]))
  end

  it "takes sentences up to the level of the sheet, and never below the second" do
    {"你好嗎？你好！" => 2, "你好，你好好！" => 3}.each do |text, level|
      sentence = create(:lexeme, :sentence, text:, meanings: {"ru" => text})
      SentenceProfile.find_by!(lexeme: sentence).update!(tbcl_index: level)
      SentenceWord.create!(sentence:, lexeme: @ni, gdex: 5)
    end

    list = [{"traditional" => "你", "level" => "基礎-第1級", "source" => "hanzi"}]
    later = [{"traditional" => "你", "level" => "基礎-第3級", "source" => "hanzi"}]

    first = described_class.new(level: 1, locale: :ru, list:).sentence_candidates(5)
    third = described_class.new(level: 3, locale: :ru, list: later).sentence_candidates(5)

    expect(first["你"].map(&:text)).to(eq(["你好嗎？你好！"]))
    expect(third["你"].map(&:text)).to(contain_exactly("你好嗎？你好！", "你好，你好好！"))
  end

  it "shows only the reviewed example words, in their order, a dictionary word outside the database included" do
    link(word("你們", "ㄋㄧˇ ˙ㄇㄣ", "nǐmen", {"tbcl_grade" => 1}), @ni)
    sheet_data["readings"] = {
      "你" => [
        {
          "zhuyin" => "ㄋㄧˇ",
          "pinyin" => "nǐ",
          "words" => [
            {
              "text" => "你我",
              "zhuyin" => "ㄋㄧˇ ㄨㄛˇ",
              "pinyin" => "nǐwǒ",
              "meanings" => {"ru" => "ты и я"}
            }
          ]
        }
      ]
    }
    sheet_data["example_words"] = {"你" => %w[你我 你們], "好" => []}

    rows = described_class.new(level: 1, locale: :ru).rows.index_by(&:text)

    expect(rows["你"].main.words.map { |shown| [shown.text, shown.meaning] }).to(
      eq([["你我", "ты и я"], ["你們", "слово 你們"]])
    )
    expect(rows["好"].main.words).to(be_empty)
  end

  it "reads a Ministry example as the correction of its reading says" do
    sheet_data["readings"] = {
      "你" => [
        {
          "zhuyin" => "ㄋㄧˇ",
          "pinyin" => "nǐ",
          "words" => [{"text" => "你媽", "zhuyin" => "ㄋㄧˇ ㄇㄚˇ", "pinyin" => "nǐmǎ"}]
        }
      ]
    }
    sheet_data["example_words"] = {"你" => %w[你媽]}
    sheet_data["word_readings"] = {"你媽" => {"zhuyin" => "ㄋㄧˇ ㄇㄚ", "pinyin" => "nǐmā"}}

    example = described_class.new(level: 1, locale: :ru).rows.find { |row| row.text == "你" }.main.words.sole

    expect(example).to(have_attributes(zhuyin: "ㄋㄧˇ ㄇㄚ", pinyin: "nǐmā"))
  end

  it "prints the reviewed meaning of a word instead of the dictionary's, language by language" do
    link(word("你們", "ㄋㄧˇ ˙ㄇㄣ", "nǐmen", {"tbcl_grade" => 1}), @ni)
    stored = {
      "text" => "你我",
      "zhuyin" => "ㄋㄧˇ ㄨㄛˇ",
      "pinyin" => "nǐwǒ",
      "meanings" => {"en" => "old", "ru" => "старое"}
    }
    sheet_data["readings"] = {"你" => [{"zhuyin" => "ㄋㄧˇ", "pinyin" => "nǐ", "words" => [stored]}]}
    sheet_data["example_words"] = {"你" => %w[你我 你們]}
    sheet_data["word_meanings"] = {
      "你我" => {"ru" => "мы с тобой"},
      "你們" => {"ru" => "вы (много людей)"}
    }

    shown = %i[ru en].to_h do |locale|
      row = described_class.new(level: 1, locale:).rows.find { |found| found.text == "你" }
      [locale, row.main.words.map(&:meaning)]
    end

    expect(shown).to(eq(ru: ["мы с тобой", "вы (много людей)"], en: %w[old 你們]))
  end

  it "takes a new version when its data changes, so that nothing older is served" do
    before = described_class.version
    allow(described_class::DATA).to(
      receive(:value).and_return(sheet_data.merge("word_meanings" => {"你好" => {"ru" => "привет"}}))
    )

    expect(described_class.version).not_to(eq(before))
  end

  it "gives a component the meaning it has inside the character, by its role where the shape stands for another" do
    sheet_data["component_meanings"] = {"女" => {"ru" => "женская часть"}, "母" => {"ru" => "мать"}}

    expect(described_class.new(level: 1, locale: :ru).rows.find { |row| row.text == "媽" }.semantic_meaning).to(
      eq("женская часть")
    )

    sheet_data["component_roles"] = {"媽" => "母"}

    expect(described_class.new(level: 1, locale: :ru).rows.find { |row| row.text == "媽" }.semantic_meaning).to(
      eq("мать")
    )
  end

  it "leads with the reading chosen for a character" do
    sheet_data["readings"] = {
      "你" => [
        {"zhuyin" => "ㄋㄧˇ", "pinyin" => "nǐ", "words" => []},
        {"zhuyin" => "ㄋㄧˊ", "pinyin" => "ní", "words" => []}
      ]
    }
    sheet_data["leading_readings"] = {"你" => "ㄋㄧˊ"}

    row = described_class.new(level: 1, locale: :ru).rows.find { |found| found.text == "你" }

    expect(row.readings.map(&:zhuyin)).to(eq(%w[ㄋㄧˊ ㄋㄧˇ]))
  end
end
