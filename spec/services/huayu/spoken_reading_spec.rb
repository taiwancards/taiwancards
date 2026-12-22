# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::SpokenReading do
  def lexeme(text, kind, pinyin, zhuyin, data: {})
    create(:lexeme, text:, kind:, readings: {"pinyin" => pinyin, "zhuyin" => zhuyin}, data:)
  end

  def spoken(text, standalone: true)
    described_class.pick(described_class.lexemes_for([text])[text], standalone:)&.dig("pinyin")
  end

  it "reads a particle standing alone in a sentence the way it is shown, with the neutral tone" do
    lexeme("著", :character, "zhuó", "ㄓㄨㄛˊ")
    lexeme("著", :word, "zhe", "˙ㄓㄜ")
    lexeme("地", :character, "dì", "ㄉㄧˋ")
    lexeme("地", :word, "de", "˙ㄉㄜ")

    expect([spoken("著"), spoken("地")]).to(eq(%w[zhe de]))
  end

  it "keeps the character's own reading when the word reading is a full tone" do
    lexeme("得", :character, "de", "˙ㄉㄜ")
    lexeme("得", :word, "dé", "ㄉㄜˊ")

    expect(spoken("得")).to(eq("de"))
  end

  it "reads 和 alone as hàn and left over inside an unknown phrase as hé" do
    readings = [{"pinyin" => "hàn", "zhuyin" => "ㄏㄢˋ"}, {"pinyin" => "hé", "zhuyin" => "ㄏㄜˊ"}]
    lexeme("和", :character, "hàn", "ㄏㄢˋ", data: {"readings" => readings})
    lexeme("和", :word, "hé", "ㄏㄜˊ")

    expect(spoken("和")).to(eq("hàn"))
    expect(spoken("和", standalone: false)).to(eq("hé"))
  end

  it "takes a longer text from its word or collocation entry" do
    lexeme("你好", :word, "nǐ hǎo", "ㄋㄧˇ ㄏㄠˇ")
    lexeme("國定假日", :collocation, "guó dìng jià rì", "ㄍㄨㄛˊ ㄉㄧㄥˋ ㄐㄧㄚˋ ㄖˋ")

    expect([spoken("你好"), spoken("國定假日"), spoken("謎語")]).to(
      eq(["nǐ hǎo", "guó dìng jià rì", nil])
    )
  end

  it "counts only common words, not names or set phrases, when splitting an unknown phrase" do
    lexeme("甜甜", :word, "Tiántián", "ㄊㄧㄢˊ ㄊㄧㄢˊ")
    lexeme("呱呱", :collocation, "gū gū", "ㄍㄨ ㄍㄨ")
    lexeme("溫和", :word, "wēnhé", "ㄨㄣ ㄏㄜˊ")
    found = described_class.lexemes_for(%w[甜甜 呱呱 溫和])

    expect(%w[甜甜 呱呱 溫和].map { |text| described_class.word?(found[text]) }).to(eq([false, false, true]))
  end

  it "splits an unknown phrase into the longest known words" do
    known = %w[氣候 溫和 溫].to_set

    expect(described_class.pieces("氣候溫和", known.method(:include?))).to(eq(%w[氣候 溫和]))
    expect(described_class.pieces("和局", known.method(:include?))).to(eq(%w[和 局]))
  end

  describe ".in_context" do
    def said(marked)
      units = marked.split
      at = units.index { |unit| unit.start_with?("*") }
      units[at] = units[at].delete_prefix("*")
      described_class.in_context(units.join, units.grep(/\p{Han}/))[at]&.fetch("pinyin")
    end

    {
      "這 條 路 很 *長" => "cháng",
      "排隊 的 人 好 *長" => "cháng",
      "多 *長 時間" => "cháng",
      "時間 不 *長" => "cháng",
      "他 *長 得 很 高" => "zhǎng",
      "我 *得 走 了" => "děi",
      "寫 *得 十分 好" => "de",
      "說 *得 對" => "de",
      "慢慢 *地 走" => "de",
      "這 塊 *地 很 大" => "dì",
      "這 *匹 馬" => "pī",
      "*倒 水" => "dào",
      "我 *教 你" => "jiāo",
      "好 *累 啊" => "lèi",
      "請 *還 給 我" => "huán",
      "我 *還 沒 吃" => "hái",
      "研究所 *所長" => "suǒzhǎng",
      "發揮 *所長" => "suǒcháng",
      "塑膠袋 *盛裝 高溫 食品" => "chéngzhuāng",
      "我 的 *曾 祖母" => "zēng",
      "我 姓 *曾" => "zēng",
      "發射 砲 *彈" => "dàn",
      "三 *個人" => "gerén",
      "我 *個人 的 意見" => "gèrén",
      "*噍 吧 哖" => "jiāo",
      "主計 *長 說" => "zhǎng",
      "光明正大 *地 賣" => "de",
      "最後 一 *哩 路" => "lǐ",
      "你 還 真 有 辦法 *哩" => "li",
      "我 看 *得到" => "dedào",
      "他 *得到 機會" => "dédào",
      "他 不 是 做 這 一 *行 的" => "háng",
      "用 皮尺 *量 臀圍" => "liáng",
      "老太太 *還 給 了 我 一個 紅包" => "hái",
      "八月 *分 的 天氣" => "fèn",
      "你 一定 要 買 *喔" => "o",
      "*喔 ， 我 知道 了" => "ō",
      "不 亦 *說 乎" => "yuè"
    }.each do |sentence, pinyin|
      it "reads #{sentence.delete(" ").sub("*", "·")} as #{pinyin}" do
        expect(said(sentence)).to(eq(pinyin))
      end
    end

    it "sees a pause and a number between two words" do
      expect(described_class.in_context("不會很，長得快", %w[不會 很 長 得 快])[2]["pinyin"]).to(
        eq("zhǎng")
      )
      expect(described_class.in_context("長5公里", %w[長 公里])[0]["pinyin"]).to(eq("cháng"))
      expect(described_class.in_context("58個人", %w[個人])[0]["pinyin"]).to(eq("gerén"))
    end

    it "looks back past a closing quote and stops at an opening one" do
      expect(described_class.in_context("「福」倒了", %w[福 倒 了])[1]["pinyin"]).to(eq("dào"))
      expect(
        described_class.in_context("規定是「得」設置專區", %w[規定 是 得 設置 專區])[2]["pinyin"]
      )
        .to(eq("dé"))
    end

    it "leaves a character on its own and characters with one reading to the dictionary" do
      expect(described_class.in_context("長", %w[長])).to(eq([]))
      expect(described_class.in_context("你好嗎", %w[你好 嗎])).to(eq([]))
    end
  end

  it "reads a word without a card the way the Ministry dictionary does" do
    expect(described_class.unlisted("長頸鹿")).to(
      eq("pinyin" => "chángjǐnglù", "zhuyin" => "ㄔㄤˊ ㄐㄧㄥˇ ㄌㄨˋ")
    )
  end
end
