# frozen_string_literal: true

require "rails_helper"

RSpec.describe Textbook::Cloze do
  let(:token) { Huayu::TextAnalyzer::Token }

  def tokens(*texts)
    texts.map { |text|
      token.new(kind: text.length > 1 ? :word : :char, text:, lexeme: nil, chars: [])
    }
  end

  def shape(pieces)
    pieces.map do |piece|
      case piece.kind
      when :gap
        [:gap, piece.gap.index, piece.inside.map(&:text)]
      else
        [piece.kind, piece.text]
      end
    end
  end

  it "parses text runs and gaps in order" do
    pieces = described_class.parse("我[喜歡]喝[茶]。")

    expect(pieces).to(
      eq(
        [
          "我",
          described_class::Gap.new(index: 0, answer: "喜歡"),
          "喝",
          described_class::Gap.new(index: 1, answer: "茶"),
          "。"
        ]
      )
    )
  end

  it "gives the answers and the plain sentence" do
    expect(described_class.answers("[他]明天[來]。")).to(eq(%w[他 來]))
    expect(described_class.plain("[他]明天[來]。")).to(eq("他明天來。"))
  end

  it "reports nested, empty and unbalanced brackets" do
    expect(described_class.problems("我[喜[歡]]茶")).to(include("nested brackets"))
    expect(described_class.problems("我[]茶")).to(eq(["empty brackets"]))
    expect(described_class.problems("我[喜歡茶")).to(eq(["unbalanced brackets"]))
    expect(described_class.problems("我喜歡]茶")).to(eq(["unbalanced brackets"]))
    expect(described_class.problems("我[喜歡]茶")).to(be_empty)
  end

  it "replaces the tokens a gap covers with the gap" do
    layout = described_class.layout("我[喜歡]喝[茶]。", tokens("我", "喜歡", "喝", "茶", "。"))

    expect(shape(layout)).to(
      eq([[:token, "我"], [:gap, 0, ["喜歡"]], [:token, "喝"], [:gap, 1, ["茶"]], [:token, "。"]])
    )
    expect(layout[1].inside.first.kind).to(eq(:token))
  end

  it "numbers the gaps from the offset of the line" do
    layout = described_class.layout("[茶]。", tokens("茶", "。"), offset: 2)

    expect(layout.first.gap.index).to(eq(2))
  end

  it "keeps the uncovered part of a token that straddles a gap as plain text" do
    layout = described_class.layout("大[茶杯]好", tokens("大茶", "杯好"))

    expect(shape(layout)).to(eq([[:text, "大"], [:gap, 0, %w[茶 杯]], [:text, "好"]]))
  end

  it "falls back to plain runs when the tokens do not spell the sentence" do
    layout = described_class.layout("我[喜歡]茶", tokens("我", "茶"))

    expect(shape(layout)).to(eq([[:text, "我"], [:gap, 0, ["喜歡"]], [:text, "茶"]]))
  end
end
