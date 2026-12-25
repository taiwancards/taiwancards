# frozen_string_literal: true

require "rails_helper"

RSpec.describe ZhuyinHelper do
  def bases(html)
    Nokogiri::HTML.fragment(html).css("ruby .base").map(&:text)
  end

  def plain(html)
    fragment = Nokogiri::HTML.fragment(html)
    fragment.css("ruby").each(&:remove)
    fragment.text
  end

  it "sets a word without a reading on the same blocks as a word with one, so both stand on one line" do
    html = Nokogiri::HTML.fragment(helper.zhuyin_bare("同學"))

    expect(html.at_css("span.zy-run.zy-right > ruby.zy").css("span.base").map(&:text)).to(eq(%w[同 學]))
    expect(html.css("rt")).to(be_empty)
    expect(helper.zhuyin_bare("ABC")).not_to(include("ruby"))
  end

  it "pairs every character with its syllable" do
    expect(bases(helper.zhuyin_ruby("那邊", "ㄋㄚˋ ㄅㄧㄢ"))).to(eq(%w[那 邊]))
  end

  it "reads over brackets the reading leaves out" do
    html = helper.zhuyin_ruby("（台）斤", "ㄊㄞˊ ㄐㄧㄣ")

    expect(bases(html)).to(eq(%w[台 斤]))
    expect(plain(html)).to(eq("（）"))
  end

  it "keeps a mixed-script word paired when the reading covers it" do
    expect(bases(helper.zhuyin_ruby("K書", "ㄎㄟ ㄕㄨ"))).to(eq(%w[K 書]))
  end

  it "falls back to plain text when the counts disagree" do
    html = helper.zhuyin_ruby("故宮博物院", "ㄍㄨˋ ㄍㄨㄥ")

    expect(bases(html)).to(be_empty)
    expect(plain(html)).to(eq("故宮博物院"))
  end

  it "falls back to plain text without a reading" do
    expect(bases(helper.zhuyin_ruby("ABC", ""))).to(be_empty)
  end

  describe "#zhuyin_clip" do
    it "answers from the clips that exist in public/zhuyin" do
      on_disk = ZhuyinHelper::CLIP_DIR.glob("*.opus").map { |path| path.basename(".opus").to_s }

      expect(ZhuyinHelper.clip_symbols).to(be_frozen)
      expect(ZhuyinHelper.clip_symbols.to_a).to(match_array(on_disk))
      expect(helper.zhuyin_clips("ㄅㄚˋ")).to(eq([["ㄅ", "/zhuyin/ㄅ.opus"], ["ㄚ", "/zhuyin/ㄚ.opus"]]))
    end
  end

  it "prints the dictionary tone of a changed syllable small beside the spoken one" do
    html = Nokogiri::HTML.fragment(helper.reading_text("hén\u2063ˇhǎo"))

    expect(html.text).to(eq("hénˇhǎo"))
    expect(html.css(".tone-base").map(&:text)).to(eq(["ˇ"]))
  end

  it "puts the dictionary tone inside the ruby of a changed syllable" do
    html = Nokogiri::HTML.fragment(helper.zhuyin_ruby("很好", "ㄏㄣˊ\u2063ˇ ㄏㄠˇ"))

    expect(html.css("rt").first.css(".t, .tone-base").map(&:text)).to(eq(%w[ˊ ˇ]))
    expect(html.text).not_to(include("\u2063"))
  end

  it "gives the dictionary tone no room of its own inside a pinyin word" do
    pinyin = helper.said_text("眉角角", pinyin: "méijiǎojiǎo")
    zhuyin = helper.said_text("眉角角", zhuyin: "ㄇㄟˊ ㄐㄧㄠˇ ㄐㄧㄠˇ")

    expect(Nokogiri::HTML.fragment(pinyin).css(".tone-base.tone-base-latin").map(&:text)).to(eq(["ˇ"]))
    expect(Nokogiri::HTML.fragment(zhuyin).css(".tone-base").map { |mark| mark["class"] }).to(eq(["tone-base"]))
  end
end
