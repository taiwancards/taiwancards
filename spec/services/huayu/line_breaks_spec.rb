# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::LineBreaks do
  before do
    %w[捷運站 桌子 椅子 謝謝 國家 三明治 你好].each { |text| create(:lexeme, kind: :word, text:) }
    Huayu::TextAnalyzer.reset_vocabulary!
  end

  after { Huayu::TextAnalyzer.reset_vocabulary! }

  def lines(text) = described_class.groups(described_class.units(text)).map { |group| group.flatten.map(&:text).join }

  it "covers the text without losing or adding a character" do
    ["我要去捷運站。", " 你好 Amy，\n謝謝！", "「你好」，……LINE 02-1234", "。", ""].each do |
        text
      |
      expect(described_class.units(text).map(&:text).join).to(eq(text))
    end
  end

  it "keeps a word whole and glues the punctuation to the word before, an opening quote to the word after" do
    expect(lines("我要去捷運站。")).to(eq(%w[我要 去 捷運站。]))
    expect(lines("謝謝，「椅子」。")).to(eq(%w[謝謝， 「椅子」。]))
  end

  it "never leaves one character alone at the start or at the end" do
    expect(lines("那三明治？")).to(eq(%w[那三明治？]))
    expect(lines("謝謝桌子椅子嗎？")).to(eq(%w[謝謝 桌子 椅子嗎？]))
    expect(lines("好。")).to(eq(%w[好。]))
  end

  it "keeps a number with the rest of the number and with its measure word" do
    expect(lines("你好五十歲國家")).to(eq(%w[你好 五十歲 國家]))
    expect(lines("謝謝一個國家")).to(eq(%w[謝謝 一個 國家]))
    expect(lines("謝謝3個國家")).to(eq(%w[謝謝 3個 國家]))
    expect(lines("謝謝三點半椅子")).to(eq(%w[謝謝 三點半 椅子]))
    expect(lines("你好 9 日，國家")).to(eq(["你好", " ", "9 日，", "國家"]))
    expect(lines("你好 9 國家")).to(eq(["你好", " ", "9", " ", "國家"]))
  end

  it "keeps a doubled character together" do
    expect(lines("桌子黃黃的椅子")).to(eq(%w[桌子 黃黃 的 椅子]))
  end
end
