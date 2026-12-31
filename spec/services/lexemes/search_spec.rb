# frozen_string_literal: true

require "rails_helper"

RSpec.describe Lexemes::Search do
  def word(text, pinyin, zhuyin, score:, meaning: "meaning", kind: :word)
    create(
      :lexeme,
      kind:,
      text:,
      score:,
      readings: {"pinyin" => pinyin, "zhuyin" => zhuyin},
      meanings: {"en" => meaning},
      data: {"readings" => [{"pinyin" => pinyin, "zhuyin" => zhuyin}]}
    )
  end

  def texts(query)
    described_class.new.call(query).results.map { |result| result.lexeme.text }
  end

  describe "tones" do
    before do
      word("是", "shì", "ㄕˋ", score: 1, kind: :character, meaning: "to be")
      word("十", "shí", "ㄕˊ", score: 2, kind: :character, meaning: "ten")
      word("使", "shǐ", "ㄕˇ", score: 80, kind: :character, meaning: "to make")
    end

    it "puts the asked-for tone first even when another tone is far more frequent" do
      expect(texts("shi2").first).to(eq("十"))
      expect(texts("shi3").first).to(eq("使"))
    end

    it "keeps the other tones, only lower down" do
      expect(texts("shi3")).to(include("是", "十"))
      expect(texts("shi3").index("使")).to(be < texts("shi3").index("是"))
    end

    it "falls back to frequency when no tone is given" do
      expect(texts("shi")).to(eq(%w[是 十 使]))
    end

    it "reads the tone from zhuyin the same way as from a digit" do
      expect(texts("ㄕˊ").first).to(eq("十"))
      expect(texts("ㄕ")).to(eq(%w[是 十 使]))
    end

    it "reads the tone from a diacritic the same way as from a digit" do
      expect(texts("shí").first).to(eq("十"))
    end

    it "honors the tones it was given when only some carry a digit" do
      word("十分", "shífēn", "ㄕˊ ㄈㄣ", score: 30)
      word("時分", "shífēn", "ㄕˊ ㄈㄣ", score: 400)
      word("市分", "shìfēn", "ㄕˋ ㄈㄣ", score: 5)

      expect(texts("shi2fen").first).to(eq("十分"))
    end
  end

  describe "words that sound the same" do
    def used(text, pinyin, zhuyin, score:, data: {})
      word(text, pinyin, zhuyin, score:).tap { |lexeme| lexeme.update!(data: lexeme.data.merge(data)) }
    end

    it "puts the word people use above one written with easier characters" do
      used("讀牌", "dúpái", "ㄉㄨˊ ㄆㄞˊ", score: 167)
      used("獨派", "dúpài", "ㄉㄨˊ ㄆㄞˋ", score: 348, data: {"register_n" => 5, "freq_rank" => 13_216})

      expect(texts("dupai")).to(eq(%w[獨派 讀牌]))
      expect(texts("ㄉㄨㄆㄞ")).to(eq(%w[獨派 讀牌]))
      expect(texts("du2pai2")).to(eq(%w[讀牌 獨派]))
    end

    it "counts the use of a word on an official list three times" do
      used(
        "缺點",
        "quēdiǎn",
        "ㄑㄩㄝ ㄉㄧㄢˇ",
        score: 29,
        data: {"register_n" => 100, "tocfl_level" => "B1"}
      )
      used("缺電", "quēdiàn", "ㄑㄩㄝ ㄉㄧㄢˋ", score: 5, data: {"register_n" => 270})
      used(
        "動靜",
        "dòngjìng",
        "ㄉㄨㄥˋ ㄐㄧㄥˋ",
        score: 5,
        data: {"register_n" => 20, "tocfl_level" => "C"}
      )
      used("東京", "dōngjīng", "ㄉㄨㄥ ㄐㄧㄥ", score: 29, data: {"register_n" => 270})

      expect(texts("quedian")).to(eq(%w[缺點 缺電]))
      expect(texts("dongjing")).to(eq(%w[東京 動靜]))
    end

    it "counts two spellings of one word together and puts the main one first" do
      used("臺大", "táidà", "ㄊㄞˊ ㄉㄚˋ", score: 31, data: {"register_n" => 40})
      used("台大", "táidà", "ㄊㄞˊ ㄉㄚˋ", score: 30, data: {"register_n" => 60})
      used("抬大", "táidà", "ㄊㄞˊ ㄉㄚˋ", score: 20, data: {"register_n" => 80})

      expect(texts("taida")).to(eq(%w[臺大 台大 抬大]))
    end

    it "weighs the frequency list with the corpus counts and falls back to the score" do
      used("甲乙", "jiǎyǐ", "ㄐㄧㄚˇ ㄧˇ", score: 10)
      used("假以", "jiǎyǐ", "ㄐㄧㄚˇ ㄧˇ", score: 20)
      used("甲蟻", "jiǎyǐ", "ㄐㄧㄚˇ ㄧˇ", score: 30, data: {"freq_rank" => 9_000})

      used("甲椅", "jiǎyǐ", "ㄐㄧㄚˇ ㄧˇ", score: 40, data: {"register_n" => 2})

      expect(texts("jiayi")).to(eq(%w[甲蟻 甲椅 甲乙 假以]))
    end
  end

  it "does not take two syllables typed in pinyin for one syllable of zhuyin" do
    word("食物", "shíwù", "ㄕˊ ㄨˋ", score: 52)
    word("書", "shū", "ㄕㄨ", score: 4)

    expect(texts("shiwu")).to(eq(%w[食物]))
  end

  describe "spellings" do
    before { word("學校", "xuéxiào", "ㄒㄩㄝˊ ㄒㄧㄠˋ", score: 5, meaning: "school") }

    it "finds the same word however the reading is written" do
      [
        "xuéxiào",
        "xué xiào",
        "xue2xiao4",
        "xue2 xiao4",
        "xuexiao",
        "xue xiao",
        "ㄒㄩㄝˊㄒㄧㄠˋ",
        "ㄒㄩㄝㄒㄧㄠ"
      ].each do |query|
        expect(texts(query)).to(include("學校"))
      end
    end

    it "finds it by hanzi and by meaning too" do
      expect(texts("學校")).to(include("學校"))
      expect(texts("school")).to(include("學校"))
    end
  end

  describe "the other spelling of 臺 and 台" do
    it "finds a word held only as 台 when it is typed with 臺" do
      word("台啤", "táipí", "ㄊㄞˊ ㄆㄧˊ", score: 50, meaning: "Taiwan Beer")

      result = described_class.new.call("臺啤").results.first
      expect([result.lexeme.text, result.tier]).to(eq(["台啤", described_class::EXACT]))
    end

    it "finds a word held only as 臺 when it is typed with 台" do
      word("臺積電", "táijīdiàn", "ㄊㄞˊ ㄐㄧ ㄉㄧㄢˋ", score: 50, meaning: "TSMC")

      expect(texts("台積電").first).to(eq("臺積電"))
    end

    it "returns both spellings when both are held" do
      word("台海", "táihǎi", "ㄊㄞˊ ㄏㄞˇ", score: 60, meaning: "Strait")
      word("臺海", "táihǎi", "ㄊㄞˊ ㄏㄞˇ", score: 40, meaning: "the Taiwan Strait")

      expect(texts("台海").first(2)).to(eq(%w[臺海 台海]))
    end
  end

  describe "a variant spelling the dictionary does not hold" do
    it "finds a word by its whole-word variant" do
      word("砲戰", "pàozhàn", "ㄆㄠˋ ㄓㄢˋ", score: 50, meaning: "artillery battle")

      result = described_class.new.call("炮戰").results.first
      expect([result.lexeme.text, result.tier]).to(eq(["砲戰", described_class::EXACT]))
    end

    it "finds a word by its variant character" do
      word("雙脣音", "shuāngchúnyīn", "ㄕㄨㄤ ㄔㄨㄣˊ ㄧㄣ", score: 50, meaning: "bilabial")

      expect(texts("雙唇音").first).to(eq("雙脣音"))
    end
  end

  describe "what the quick panel returns" do
    before do
      15.times { |index| word("詞#{index}", "cí", "ㄘˊ", score: index + 1, meaning: "word #{index}") }
      source = ContentSource.find_by(slug: "corpus") ||
        ContentSource.create!(
          slug: "corpus",
          license_commercial: true,
          name: "Corpus",
          register: :colloquial,
          enabled: true,
          enabled_for_admins: true,
          attribution: "Corpus."
        )
      create(:lexeme, kind: :sentence, text: "我去學校。", score: 1, content_sources: [source])
    end

    it "never returns more than ten rows and says when it held some back" do
      page = described_class.new.call("ci")

      expect(page.results.length).to(eq(10))
      expect(page.truncated).to(be(true))
    end

    it "leaves sentences out" do
      expect(texts("我去學校。")).not_to(include("我去學校。"))
    end

    it "returns nothing for a blank query" do
      expect(described_class.new.call("  ").results).to(be_empty)
    end
  end

  describe "readings that the data stores awkwardly" do
    it "finds a word whose zhuyin syllables are split by a full-width space" do
      create(
        :lexeme,
        kind: :word,
        text: "我們",
        score: 3,
        readings: {"pinyin" => "wǒmen", "zhuyin" => "ㄨㄛˇ　˙ㄇㄣ"},
        meanings: {"en" => "we"},
        data: {"readings" => [{"pinyin" => "wǒmen", "zhuyin" => "ㄨㄛˇ　˙ㄇㄣ"}]}
      )

      ["ㄨㄛˇ˙ㄇㄣ", "ㄨㄛˇ　˙ㄇㄣ", "ㄨㄛㄇㄣ", "wo3men5", "women"].each do |query|
        expect(texts(query)).to(include("我們"), "expected #{query} to find 我們")
      end
    end

    it "does not let a meaning drown out a one-syllable reading" do
      word("啊", "a", "ㄚ", score: 90, kind: :character, meaning: "ah")
      10.times { |index| word("詞#{index}", "cí", "ㄘˊ", score: index + 1, meaning: "a thing number #{index}") }

      expect(texts("ㄚ")).to(include("啊"))
      expect(texts("a")).to(include("啊"))
    end
  end

  describe "words borrowed from Taiwanese Hokkien" do
    it "finds a word by the way Taiwanese Hokkien says it, not by its characters" do
      create(
        :lexeme,
        kind: :word,
        text: "歹勢",
        score: 40,
        readings: {"pinyin" => "dǎishì", "zhuyin" => "ㄉㄞˇ ㄕˋ"},
        meanings: {"en" => "sorry"},
        data: {
          "readings" => [{"pinyin" => "dǎishì", "zhuyin" => "ㄉㄞˇ ㄕˋ"}],
          "hokkien" => {
            "tailo" => "pháinn-sè",
            "reading" => "native",
            "say" => {"zhuyin" => "ㄆㄞˋ ㄙㄝˋ", "pinyin" => "pài sè"}
          }
        }
      )

      [
        "paise",
        "pài sè",
        "pai4se4",
        "ㄆㄞˋㄙㄝˋ",
        "ㄆㄞㄙㄝ",
        "pháinn-sè",
        "phainn-se",
        "phainnse",
        "dǎishì"
      ].each do |query|
        expect(texts(query)).to(include("歹勢"), "expected #{query} to find 歹勢")
      end
    end

    it "finds a word whose Hokkien sound is not a Mandarin syllable at all" do
      create(
        :lexeme,
        kind: :word,
        text: "囝仔",
        score: 60,
        readings: {"pinyin" => "jiǎnzǐ", "zhuyin" => "ㄐㄧㄢˇ ㄗˇ"},
        meanings: {"en" => "child"},
        data: {
          "readings" => [{"pinyin" => "jiǎnzǐ", "zhuyin" => "ㄐㄧㄢˇ ㄗˇ"}],
          "hokkien" => {
            "tailo" => "gín-á",
            "reading" => "native",
            "say" => {"zhuyin" => "ㄍㄧㄣˇ ㄚˋ", "pinyin" => "gǐn à"}
          }
        }
      )

      ["gina", "gǐn à", "gin-a", "gín-á"].each do |query|
        expect(texts(query)).to(include("囝仔"), "expected #{query} to find 囝仔")
      end
    end

    it "keeps a Hokkien sound below a word that really reads that way in Mandarin" do
      create(
        :lexeme,
        kind: :word,
        text: "派色",
        score: 5,
        readings: {"pinyin" => "pàisè", "zhuyin" => "ㄆㄞˋ ㄙㄝˋ"},
        meanings: {"en" => "a made-up test word"},
        data: {"readings" => [{"pinyin" => "pàisè", "zhuyin" => "ㄆㄞˋ ㄙㄝˋ"}]}
      )
      create(
        :lexeme,
        kind: :word,
        text: "歹勢",
        score: 1,
        readings: {"pinyin" => "dǎishì", "zhuyin" => "ㄉㄞˇ ㄕˋ"},
        meanings: {"en" => "sorry"},
        data: {
          "readings" => [{"pinyin" => "dǎishì", "zhuyin" => "ㄉㄞˇ ㄕˋ"}],
          "hokkien" => {
            "tailo" => "pháinn-sè",
            "reading" => "native",
            "say" => {"zhuyin" => "ㄆㄞˋ ㄙㄝˋ", "pinyin" => "pài sè"}
          }
        }
      )

      expect(texts("paise").index("派色")).to(be < texts("paise").index("歹勢"))
    end
  end

  describe "a homonym" do
    it "is found by the gloss of its page entry while it shows the dictionary headline" do
      lexeme = create(
        :lexeme,
        kind: :word,
        text: "幸福",
        score: 5,
        readings: {"pinyin" => "xìngfú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"},
        meanings: {"en" => "happiness"},
        data: {"page" => {"meanings" => {"en" => "Xingfu (MRT station)"}}}
      )

      results = described_class.new.call("MRT station").results

      expect(results.map(&:lexeme)).to(include(lexeme))
      expect(results.find { |result| result.lexeme == lexeme }.tier).to(eq(described_class::MEANING))
      expect(lexeme.meaning(:en)).to(eq("happiness"))
    end
  end

  describe "a term typed in the reader's own language" do
    def found(query) = described_class.new(user: nil).call(query).map { |result| result.lexeme.text }

    before do
      create(:lexeme, kind: :word, text: "測試外送", meanings: {"en" => "to deliver food", "ru" => "доставка"},
                      data: {"freq_rank" => 5})
      create(:lexeme, kind: :word, text: "測試左葉", meanings: {"en" => "left lobe (of the liver)"},
                      data: {"freq_rank" => 9})
      create(:lexeme, kind: :word, text: "測試肝臟", meanings: {"en" => "liver", "ja" => "肝臓；肝"})
    end

    it "puts the exact gloss before the word inside a gloss and the word before a piece of another word" do
      expect(found("liver")).to(eq(%w[測試肝臟 測試左葉 測試外送]))
    end

    it "finds a Japanese term by its whole gloss" do
      expect(found("肝臓")).to(eq(%w[測試肝臟]))
    end

    it "lists the usual form of a medical term before its variant" do
      create(:lexeme, kind: :word, text: "測試甲像", meanings: {"en" => "test scan"},
                      data: {"med" => {"standard" => "測試乙影像"}})
      create(:lexeme, kind: :word, text: "測試乙影像", meanings: {"en" => "test scan"})

      expect(found("test scan")).to(eq(%w[測試乙影像 測試甲像]))
    end
  end
end
