# frozen_string_literal: true

require "rails_helper"

RSpec.describe Placement::ItemBank do
  def word(text, meaning, grade: 2, freq: 10, data: {}, **rest)
    create(
      :lexeme,
      kind: :word,
      text:,
      meanings: meaning.is_a?(Hash) ? meaning : {"en" => meaning},
      data: {"tocfl_level" => SentenceProfile::TOCFL_LEVELS.fetch(grade - 1), "freq_rank" => freq}.merge(data),
      **rest
    )
  end

  def character(text, meaning, pinyin, zhuyin, grade: 2, freq: 10)
    create(
      :lexeme,
      kind: :character,
      text:,
      meanings: {"en" => meaning},
      readings: {"zhuyin" => zhuyin, "pinyin" => pinyin},
      data: {"tocfl_level" => SentenceProfile::TOCFL_LEVELS.fetch(grade - 1), "freq_rank" => freq}
    )
  end

  def characters
    [
      ["媽", "mother", "mā", "ㄇㄚ"],
      ["麻", "hemp", "má", "ㄇㄚˊ"],
      ["馬", "horse", "mǎ", "ㄇㄚˇ"],
      ["罵", "scold", "mà", "ㄇㄚˋ"],
      ["八", "eight", "bā", "ㄅㄚ"],
      ["爸", "dad", "bà", "ㄅㄚˋ"]
    ]
      .each_with_index
      .map { |(text, meaning, pinyin, zhuyin), i| character(text, meaning, pinyin, zhuyin, freq: i + 1) }
  end

  def sentence(text, meanings, level:, exact: true, voiced: false)
    create(:lexeme, :sentence, text:, meanings:, level:).tap do |row|
      row.sentence_profile.update!(tocfl_exact: exact)
      row.update!(data: row.data.merge("audio" => "common_voice")) if voiced
    end
  end

  def voices(clips = {}) = allow(Huayu::CnsVoice).to(receive(:table).and_return(clips))

  def moe_clips = allow(Huayu::MoeAudio).to(
    receive(:for).and_return(
      Huayu::MoeAudio::Clip.new(scope: "words", id: "ABCD12", head_ms: 0, zhuyin: nil, pinyin: nil)
    )
  )

  def clips_for_every_text
    allow(Huayu::ListeningClips).to(receive(:for_text)) { |text|
      Huayu::ListeningClips::Row.new(
        text:,
        level: 1,
        clip: "cv_#{text.hash.abs}.mp3",
        en: nil,
        ru: nil,
        vi: nil,
        de: nil,
        ind: nil,
        ja: nil
      )
    }
  end

  def bank(seed = 42, **) = described_class.new(rng: Random.new(seed), **)

  def item(axis, grade: 2, exclude_ids: [], exclude_keys: [], seed: 42, **)
    bank(seed, **).item_for(axis:, grade:, exclude_ids:, exclude_keys:)
  end

  def draws(axis, count = 12, **) = Array.new(count) { |seed| item(axis, seed:, **) }.compact

  describe "shape shared by every multiple-choice item" do
    before { 8.times { |i| word("詞#{i}", "meaning #{i}", freq: i + 1) } }

    it "builds four distinct choices with the answer among them and the guessing chance of the format" do
      row = item("lexis")

      expect(row["choices"].length).to(eq(described_class::CHOICES))
      expect(row["choices"].uniq.length).to(eq(described_class::CHOICES))
      expect(row["choices"][row["answer"]]).to(eq(Lexeme.find(row["lexeme_id"]).meaning))
      expect(row).to(include("axis" => "lexis", "grade" => 2, "guess" => 0.25, "id" => "lexis-#{row["lexeme_id"]}"))
    end

    it "samples across the level instead of always asking the same word first" do
      expect(draws("lexis").map { |row| row["lexeme_id"] }.uniq.length).to(be > 3)
    end

    it "never repeats an excluded lexeme or item" do
      seen = draws("lexis").first

      again = draws("lexis", exclude_ids: [seen["lexeme_id"]], exclude_keys: [seen["id"]])

      expect(again.map { |row| row["id"] }).not_to(include(seen["id"]))
    end

    it "falls back to a neighboring grade and returns nothing when none can build choices" do
      expect(item("lexis", grade: 3)["grade"]).to(eq(2))
      expect(item("lexis", grade: 6)).to(be_nil)
    end

    it "asks only words that carry an official band, never one graded by the school list alone" do
      school_only = word("校詞", "school-list word", freq: 1)
      school_only.update!(data: {"tbcl_grade" => 2, "freq_rank" => 1})

      asked = draws("lexis", 30).flat_map { |row| [row["lexeme_id"], *row["choices"]] }

      expect(asked).not_to(include(school_only.id, "school-list word"))
    end
  end

  it "never offers two choices that share a meaning" do
    word("喜歡", "to like; to be fond of", freq: 1)
    word("愛", "to love; to like", freq: 2)
    5.times { |i| word("詞#{i}", "meaning #{i}", freq: i + 3) }

    expect(draws("lexis", 20).length).to(eq(20))
    draws("lexis", 20).each do |row|
      parts = row["choices"].map { |choice| choice.split(";").map(&:strip) }
      expect(parts.combination(2).none? { |left, right| left.intersect?(right) }).to(be(true))
    end
  end

  it "keeps every choice in one language when the learner's own gloss is missing" do
    word("詞零", {"en" => "zero", "de" => "null"}, freq: 1)
    6.times { |i| word("詞#{i}", {"en" => "meaning #{i}"}, freq: i + 2) }

    I18n.with_locale(:de) do
      draws("lexis", 10, locale: :de).each { |row|
        expect(row["choices"]).not_to(include("null")) unless row["choice_lang"] == "de"
      }
    end
  end

  it "excludes restricted lexemes" do
    8.times { |i| word("詞#{i}", "meaning #{i}", freq: i + 1) }
    word("受限", "restricted", freq: 1, restricted: true)

    expect(Lexeme.where(id: draws("lexis").map { |row| row["lexeme_id"] }).pluck(:restricted)).to(all(be(false)))
  end

  describe "listening to words" do
    before { moe_clips }

    it "plays a content word and never a particle, pronoun, measure word or single character" do
      6.times { |i| word("名詞#{i}", "noun #{i}", data: {"pos" => "N"}) }
      word("的話", "particle", data: {"pos" => "Ptc"})
      word("我們", "we", data: {"pos" => "N", "pos_moe" => ["代"]})
      word("一個", "one of", data: {"pos" => "M"})
      word("在", "at", data: {"pos" => "Prep"})

      texts = draws("listening", 20).map { |row| Lexeme.find(row["lexeme_id"]).text }

      expect(texts.length).to(be > 10)
      expect(texts).to(all(start_with("名詞")))
      expect(draws("listening").first["audio"]["url"]).to(be_present)
    end
  end

  describe "sentences" do
    let(:english) { %w[One. Two. Three. Four. Five. Six. Seven. Eight. Nine.] }

    def graded(level, count, prefix: "我今天在家", **)
      Array.new(count) do |i|
        sentence(
          "#{prefix}#{"一二三四五六七八九"[i]}次。",
          {"en" => "#{level} #{english[i]}", "ru" => "#{level} ру #{i}"},
          level:,
          **
        )
      end
    end

    it "asks what a sentence of exactly the requested level means among translations of the same level" do
      graded(3, 8)
      graded(2, 8, prefix: "他明天去學校")

      rows = draws("sentences", 10, grade: 3)

      expect(rows.length).to(eq(10))
      expect(rows).to(all(satisfy { |row| SentenceProfile.find_by(lexeme_id: row["lexeme_id"]).tocfl_index == 3 }))
      expect(rows.flat_map { |row| row["choices"] }).to(all(start_with("3 ")))
    end

    it "leaves out short sentences, estimated levels and rejected sentences" do
      graded(3, 8)
      short = sentence("你好嗎？", {"en" => "Short."}, level: 3)
      loose = sentence("我們一起去吃晚飯吧。", {"en" => "Loose."}, level: 3, exact: false)
      allow(described_class).to(receive(:rejected).and_return(Set["我今天在家一次。"]))

      ids = draws("sentences", 20, grade: 3).map { |row| row["lexeme_id"] }

      expect(ids.length).to(eq(20))
      expect(ids).not_to(include(short.id, loose.id, Lexeme.find_by(text: "我今天在家一次。").id))
    end

    it "plays a recorded sentence of the requested level and asks for its meaning" do
      clips_for_every_text
      graded(4, 8, voiced: true, exact: false)
      graded(4, 8, prefix: "這裡沒有錄音的", exact: false)

      row = item("listening_sentences", grade: 4)

      expect(row["audio"]["url"]).to(be_present)
      expect(row["prompt"]).to(be_nil)
      expect(Lexeme.find(row["lexeme_id"]).data["audio"]).to(eq("common_voice"))
      expect(row["choices"][row["answer"]]).to(eq(Lexeme.find(row["lexeme_id"]).meanings["en"]))
    end

    it "falls back to English translations when the learner's language has too few" do
      graded(3, 8)

      row = I18n.with_locale(:de) { item("sentences", grade: 3, locale: :de) }

      expect(row["choice_lang"]).to(eq("en"))
    end

    it "skips the axis rather than show English to a learner whose language keeps its own sentences" do
      graded(3, 8)

      expect(I18n.with_locale(:ja) { item("sentences", grade: 3, locale: :ja) }).to(be_nil)
    end
  end

  describe "items drawn from the course" do
    before do
      data = CourseFixture::DATA.deep_dup
      data["lessons"].first["exercises"] <<
        {
          "kind" => "reply",
          "zh" => "歡迎！你要喝什麼？",
          "gloss" => {"en" => "Welcome! What would you like to drink?"},
          "options" => ["我要喝茶，謝謝。", "我是學生。", "不會！", "再見！"],
          "answer" => 0
        }
      use_course_fixture(data)
    end

    it "builds a grammar gap from a course cloze with a visible blank and the line's meaning" do
      row = item("grammar", grade: 1)

      expect(row["prompt"]).to(include(described_class::BLANK))
      expect(row["prompt"]).not_to(include("{}"))
      expect(row["hint"]).to(eq("Hi! Are you An-an?"))
      expect(row["choices"][row["answer"]]).to(eq("嗎"))
      expect(row["id"]).to(eq("grammar-hello-1"))
    end

    it "asks what to answer, with the dialogue before it as context" do
      row = item("replies", grade: 1)

      expect(row["context"].last).to(eq("who" => "An-an", "zh" => "歡迎！你要喝什麼？"))
      expect(row["context"].length).to(be_between(2, described_class::CONTEXT_LINES))
      expect(row["choices"][row["answer"]]).to(eq("我要喝茶，謝謝。"))
    end

    it "never repeats a course item" do
      expect(item("grammar", grade: 1, exclude_keys: ["grammar-hello-1"])).to(be_nil)
    end

    it "uses the fixed bank above the course with a proper blank" do
      row = item("grammar", grade: 6)

      expect(row["grade"]).to(eq(6))
      expect(row["prompt"]).to(include(described_class::BLANK))
    end
  end

  describe "Taiwan usage" do
    before do
      word("計程車", "taxi (Taiwan)", grade: 3)
      ChinaMarker.create!(word: "出租車", taiwan_form: "計程車", band: :hard, active: true)
    end

    it "asks which of the two words Taiwan uses, without giving it away in the prompt" do
      row = item("taiwan")

      expect(row["prompt"]).to(eq("taxi"))
      expect(row["choices"]).to(contain_exactly("計程車", "出租車"))
      expect(row["choices"][row["answer"]]).to(eq("計程車"))
      expect(row["guess"]).to(eq(0.5))
    end

    it "is asked in Vietnamese as in every other language" do
      row = I18n.with_locale(:vi) { item("taiwan", locale: :vi) }

      expect(row["choices"]).to(contain_exactly("計程車", "出租車"))
    end
  end

  it "asks a China-variant learner to pick the traditional form and never repeats one" do
    row = item("traditional")

    expect(described_class::TRADITIONAL_PAIRS[row["choices"][row["answer"]]]).to(eq(row["prompt"]))
    expect(
      item("traditional", exclude_keys: described_class::TRADITIONAL_PAIRS.keys.map { |glyph| "traditional-#{glyph}" })
    )
      .to(be_nil)
  end

  it "prompts with the reading and never offers a homophone on the zhuyin axis" do
    characters
    character("嗎", "question particle", "ma", "ㄇㄚˊ")

    expect(draws("script", 10).length).to(eq(10))
    draws("script", 10).each do |row|
      target = Lexeme.find(row["lexeme_id"])
      expect(row["prompt"]).to(eq(target.reading("zhuyin")))
      others = Lexeme.where(text: row["choices"] - [target.text])
      expect(others.map { |other| other.reading("zhuyin") }).not_to(include(target.reading("zhuyin")))
    end
  end

  it "asks the meaning of a character on the characters axis" do
    characters

    row = item("characters")

    expect(row["prompt"]).to(eq(Lexeme.find(row["lexeme_id"]).text))
    expect(row["choices"][row["answer"]]).to(eq(Lexeme.find(row["lexeme_id"]).meaning))
  end

  it "plays a voiced syllable and answers with its tone on the tones axis" do
    characters
    voices("ㄇㄚˊ" => "ma2")

    row = item("tones")

    expect(Lexeme.find(row["lexeme_id"]).text).to(eq("麻"))
    expect(row["choices"][row["answer"]]).to(eq("2"))
    expect(row["audio"]["url"]).to(be_present)
  end

  it "answers the syllables axis in the learner's own phonetic script" do
    characters
    voices("ㄅㄚˋ" => "ba4")

    zhuyin = item("syllables")
    pinyin = item("syllables", script: "pinyin")

    expect(zhuyin["choices"][zhuyin["answer"]]).to(eq("ㄅㄚˋ"))
    expect(pinyin["choices"][pinyin["answer"]]).to(eq("bà"))
  end

  it "returns nothing for an audio axis when no clip covers the syllable" do
    characters
    voices

    expect(item("tones")).to(be_nil)
    expect(item("syllables")).to(be_nil)
  end
end
