# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::GlossReadings do
  def lexeme(text, main, *others)
    readings = [main, *others].map { |pinyin| {"pinyin" => pinyin, "zhuyin" => Huayu::Zhuyin.from_pinyin(pinyin)} }
    build(:lexeme, kind: :character, text:, readings: readings.first, data: {"readings" => readings})
  end

  def plain(entry, gloss, system, locale: :en) = described_class.new(entry, locale:).plain(gloss, system)

  def main_senses(entry, gloss, locale: :en, **) = described_class.new(entry, locale:).of_main_reading(gloss, **)

  it "keeps only the senses of the main reading, wherever the gloss puts them" do
    ground = lexeme("地", "dì", "de")

    expect(main_senses(ground, "(de) adverbial particle; (dì) earth, ground; place")).to(eq("earth, ground; place"))
    expect(main_senses(ground, "連用修飾語を作る助詞；（dì）地面、土地；場所", locale: :ja)).to(
      eq("地面、土地；場所")
    )
    expect(main_senses(ground, "частица; (ㄉㄧˋ) земля", locale: :ru)).to(eq("земля"))
    expect(main_senses(lexeme("長", "cháng", "zhǎng"), "long; (zhǎng) to grow; chief")).to(eq("long"))
    expect(main_senses(lexeme("假", "jiǎ", "jià"), "falsch; (jià) Urlaub; (jiǎ) wenn", locale: :de)).to(
      eq("falsch; wenn")
    )
    expect(main_senses(lexeme("折", "zhé", "shé"), "zhé: brechen; falten; shé: abbrechen", locale: :de)).to(
      eq("brechen; falten")
    )
  end

  it "drops a single sense that names another reading and the senses it is told to drop" do
    feel = lexeme("覺", "jué", "jiào")

    expect(main_senses(feel, "fühlen; Schlaf (gelesen jiào); merken", locale: :de)).to(eq("fühlen; merken"))
    expect(main_senses(feel, "to feel; sleep", except: ["sleep"])).to(eq("to feel"))
  end

  it "leaves a gloss without readings as it is" do
    good = lexeme("好", "hǎo", "hào")

    expect(main_senses(good, "good; (before an adjective) very")).to(eq("good; (before an adjective) very"))
    expect(main_senses(good, "tốt; (trước tính từ) rất", locale: :vi)).to(
      eq("tốt; (trước tính từ) rất")
    )
  end

  it "writes the readings inside a gloss in zhuyin" do
    entry = lexeme("和", "hàn", "hé")

    expect(plain(entry, "und (oft hàn); (hé) Summe", :zhuyin, locale: :de)).to(
      eq("und (oft ㄏㄢˋ); (ㄏㄜˊ) Summe")
    )
    expect(plain(entry, "〜と；（hé）和、合計", :zhuyin, locale: :ja)).to(
      eq("〜と；（ㄏㄜˊ）和、合計")
    )
    expect(plain(entry, "và (tiếng hàn); (hé) tổng", :zhuyin, locale: :vi)).to(
      eq("và (tiếng hàn); (ㄏㄜˊ) tổng")
    )
    expect(plain(lexeme("折", "zhé", "shé"), "zhé: brechen; shé: abbrechen", :zhuyin, locale: :de)).to(
      eq("ㄓㄜˊ: brechen; ㄕㄜˊ: abbrechen")
    )
  end

  it "leaves the ordinary words beside a reading as they are" do
    expect(plain(lexeme("什", "shí"), "(gelesen shí) vermischt", :zhuyin, locale: :de)).to(
      eq("(gelesen ㄕˊ) vermischt")
    )
  end

  it "writes zhuyin readings in pinyin" do
    entry = lexeme("人家", "rén jia", "rén jiā")

    expect(plain(entry, "другие люди; (ㄖㄣˊ ㄐㄧㄚ, книжн.) семья", :pinyin, locale: :ru)).to(
      eq("другие люди; (rén jiā, книжн.) семья")
    )
    expect(plain(entry, "(˙ㄌㄜ) частица; (ㄌㄩˋ) доля; (ㄆㄧ) слово", :pinyin, locale: :ru)).to(
      eq("(le) частица; (lǜ) доля; (pī) слово")
    )
  end

  it "writes a neutral syllable in pinyin and leaves zhuyin letters that are no syllable alone" do
    expect(plain(lexeme("公道", "gōng dào"), "(ㄍㄨㄥ ˙ㄉㄠ) справедливый", :pinyin, locale: :ru))
      .to(
        eq("(gōng dao) справедливый")
      )

    gloss = "voiced consonant (the vocal cords vibrate, as in ㄇ, ㄋ, ㄖ)"
    expect(plain(lexeme("濁音", "zhuó yīn"), gloss, nil)).to(eq(gloss))
  end

  it "takes the readings away with the words that introduce them" do
    entry = lexeme("和", "hàn", "hé")

    expect(plain(entry, "und (oft hàn); (hé) Summe", nil, locale: :de)).to(eq("und; Summe"))
    expect(plain(entry, "Stelle (z. B. 和平, gelesen hé); Rest", nil, locale: :de)).to(
      eq("Stelle (z. B. 和平); Rest")
    )
    expect(plain(entry, "(hé, klass.) Summe", nil, locale: :de)).to(eq("(klass.) Summe"))
    expect(plain(lexeme("隊員", "duì yuán"), "team member (員 -yuán, member)", nil)).to(
      eq("team member (員, member)")
    )
  end

  it "leaves names, abbreviations and Taiwanese Hokkien alone" do
    entry = lexeme("美式", "měi shì")

    [
      "American-style; (at a café) an americano",
      "sorry (respelling of Hokkien pháinn-sè)",
      "soy-braised pork (Hokkien khòng-bah)",
      "fee (à la carte)",
      "Mugen-Nō (Gattung des Nō-Theaters)",
      "Weißrussland (Abk. BY)"
    ].each { |gloss| expect(described_class.new(entry).marked(gloss)).to(eq(gloss)) }
  end

  it "marks both spellings for the switch and escapes the rest" do
    marked = described_class.new(lexeme("和", "hàn", "hé"), locale: :de).marked("<b> & (hé) Summe")

    expect(marked).to(be_html_safe)
    expect(marked).to(
      eq(
        "&lt;b&gt; &amp;<span class=\"gloss-note\"> (<span class=\"gloss-zhuyin\" lang=\"zh-TW\">ㄏㄜˊ</span>" \
          "<span class=\"gloss-pinyin\" lang=\"zh-Latn\">hé</span>)</span> Summe"
      )
    )
  end
end
