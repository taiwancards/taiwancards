# frozen_string_literal: true

require "rails_helper"

RSpec.describe MandarinLineHelper do
  def kept(html) = Nokogiri::HTML.fragment(html).children.map { |node| [node.name, node["class"], node.text] }

  it "wraps every word with its punctuation in one unbreakable box and leaves blanks between them alone" do
    expect(kept(helper.mandarin_line([helper.mandarin_word("你好"), *Huayu::LineBreaks.literals("， Amy")]))).to(
      eq([["span", "zh-keep", "你好，"], ["span", nil, " "], ["span", "zh-keep", "Amy"]])
    )
  end

  it "glues the punctuation inside a reading run and keeps every reading" do
    html = helper.zhuyin_ruby("對，好！", "ㄉㄨㄟˋ ㄏㄠˇ")
    run = Nokogiri::HTML.fragment(html).at_css(".zy-run")

    expect(run.css("ruby.zy .base").map(&:text)).to(eq(%w[對 好]))
    expect(run.css(".zh-keep").map { |node| node.at_css(".zh-mark")&.text }).to(include("，", "！"))
  end

  it "leaves a single word as it was" do
    html = helper.zhuyin_ruby("你好", "ㄋㄧˇ ㄏㄠˇ")

    expect(html).not_to(include("zh-keep"))
    expect(Nokogiri::HTML.fragment(html).css("ruby.zy").size).to(eq(2))
  end

  it "escapes what it is given" do
    expect(helper.mandarin_text("你好<b>")).to(include("&lt;"))
    expect(helper.mandarin_text(nil)).to(be_nil)
  end
end
