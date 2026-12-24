# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::PlaceSpans do
  def place!(text, kind: "village", county: "花蓮縣", township: "玉里鎮", trust: "free")
    Place.create!(text:, kind:, county:, township:, trust:)
  end

  def line(*texts)
    texts.map do |text|
      Huayu::TextAnalyzer::Token.new(kind: text.match?(/\p{Han}/) ? :word : :literal, text:, lexeme: nil, chars: [])
    end
  end

  def spans(*texts)
    tokens = line(*texts)
    described_class.new.call([tokens]).fetch(tokens, []).map { |span| [span.first, span.last, span.text] }
  end

  before do
    Place.create!(text: "玉里鎮", kind: "township", county: "花蓮縣", township: "玉里鎮", trust: "page")
  end

  it "joins the tokens of a trusted name and leaves the tokens alone" do
    place!("長橋里")
    tokens = line("我", "去", "長橋", "里")

    found = described_class.new.call([tokens])

    expect(found.fetch(tokens).map(&:text)).to(eq(%w[長橋里]))
    expect(tokens.map(&:text)).to(eq(%w[我 去 長橋 里]))
  end

  it "never joins across a literal" do
    place!("長橋里")

    expect(spans("長橋", "，", "里")).to(be_empty)
  end

  it "joins an ordinary-word name only with evidence beside it" do
    place!("合作里", trust: "cued")

    expect(spans("跟", "合作", "里")).to(be_empty)
    expect(spans("在", "合作", "里")).to(eq([[1, 2, "合作里"]]))
    expect(spans("玉里", "合作", "里")).to(eq([[1, 2, "合作里"]]))
    expect(spans("合作", "里", "居民")).to(eq([[0, 1, "合作里"]]))
  end

  it "joins a numeral name only straight after its own township" do
    place!("三民里", trust: "chained")
    place!("三民里", county: "高雄市", township: "鳳山區", trust: "chained")

    expect(spans("玉里鎮", "三民", "里")).to(eq([[1, 2, "三民里"]]))
    expect(spans("在", "三民", "里")).to(be_empty)
    expect(spans("板橋區", "三民", "里")).to(be_empty)
    expect(spans("走", "了", "三", "公里")).to(be_empty)
    expect(spans("三民", "主義")).to(be_empty)
  end

  it "prefers the longest name, then the first one" do
    place!("長橋里")
    place!("大長橋里")
    place!("里長街", kind: "road")

    expect(spans("大", "長橋", "里")).to(eq([[0, 2, "大長橋里"]]))
    expect(spans("長橋", "里", "長街")).to(eq([[0, 1, "長橋里"]]))
  end

  it "picks the namesake of the township or county named before it, else keeps them all" do
    place!("中正里")
    place!("中正里", county: "高雄市", township: "鳳山區")
    near = line("鳳山", "中正", "里")
    bare = line("去", "中正", "里")

    found = described_class.new.call([near, bare])

    expect(found.fetch(near).first.places.map(&:township)).to(eq(%w[鳳山區]))
    expect(found.fetch(bare).first.places.size).to(eq(2))
  end

  it "keeps the spans of two equal lines apart" do
    place!("長橋里")
    lines = [line("長橋", "里"), line("長橋", "里")]

    expect(described_class.new.call(lines).size).to(eq(2))
  end

  it "finds nothing when it is switched off" do
    place!("長橋里")
    stub_const("Huayu::PlaceSpans::ENABLED", false)

    expect(spans("長橋", "里")).to(be_empty)
  end

  it "leaves the tokens and the segments of the analyzer as they are" do
    place!("長橋里")
    text = "我去長橋里。"
    analyzer = Huayu::TextAnalyzer.new

    plain = analyzer.analyze_lines([text]).first.map(&:text)
    marked = analyzer.analyze_lines([text], places: true).first.map(&:text)

    expect(marked).to(eq(plain))
    expect(analyzer.segment(text)).to(eq(plain - ["。"]))
    expect(analyzer.place_spans.values.flatten.map(&:text)).to(eq(%w[長橋里]))
  end
end
