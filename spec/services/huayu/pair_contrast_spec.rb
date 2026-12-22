# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::PairContrast do
  def word(zh, zhuyin) = Huayu::WordPairs::Word.new(zh:, zhuyin:, pinyin: "", glosses: {})

  it "marks the characters that are not shared by every word of the set" do
    words = [word("聽", "ㄊㄧㄥ"), word("聽到", "ㄊㄧㄥ ㄉㄠˋ"), word("聽說", "ㄊㄧㄥ ㄕㄨㄛ")]

    expect(described_class.new(words).marks).to(eq([[nil], [nil, :form], [nil, :form]]))
  end

  it "marks only the tone when the words sound alike but for it" do
    words = [word("買", "ㄇㄞˇ"), word("賣", "ㄇㄞˋ")]

    expect(described_class.new(words).marks).to(eq([[:tone], [:tone]]))
  end

  it "marks nothing when the words share neither a character nor a sound" do
    words = [word("二", "ㄦˋ"), word("兩", "ㄌㄧㄤˇ")]
    same = [word("帶", "ㄉㄞˋ"), word("戴", "ㄉㄞˋ")]

    expect(described_class.new(words).marks).to(eq([[nil], [nil]]))
    expect(described_class.new(same).marks).to(eq([[nil], [nil]]))
  end
end
