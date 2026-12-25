# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::SyllablePairs do
  it "sets each pinyin syllable against its own zhuyin syllable, written together or apart" do
    pairs = [["ㄇㄨˋ", "mù"], ["ㄉㄧˋ", "dì"]]

    expect(described_class.call("ㄇㄨˋ ㄉㄧˋ", "mùdì")).to(eq(pairs))
    expect(described_class.call("ㄇㄨˋ ㄉㄧˋ", "mù dì")).to(eq(pairs))
  end

  it "takes the split the zhuyin asks for" do
    expect(described_class.call("ㄒㄧ ㄢ", "xī'ān")).to(eq([["ㄒㄧ", "xī"], ["ㄢ", "ān"]]))
    expect(described_class.call("ㄒㄧㄢ", "xiān")).to(eq([["ㄒㄧㄢ", "xiān"]]))
    expect(described_class.call("ㄈㄤˇ ㄢˋ", "fǎngàn")).to(eq([["ㄈㄤˇ", "fǎng"], ["ㄢˋ", "àn"]]))
  end

  it "keeps capitals, written letters and the dictionary tone beside a changed one" do
    spoken = Huayu::SpokenTones.pair("不錯", "ㄅㄨˋ ㄘㄨㄛˋ", "búcuò")

    expect(described_class.call(*spoken).map(&:last)).to(eq(["bú#{Huayu::SpokenTones.mark(4)}", "cuò"]))
    expect(described_class.call("ㄊㄞˊ ㄅㄟˇ", "Táiběi").map(&:last)).to(eq(%w[Tái běi]))
    expect(described_class.call("Q ㄊㄢˊ", "Q tán")).to(eq([["Q", "Q"], ["ㄊㄢˊ", "tán"]]))
  end

  it "refuses readings that do not say the same" do
    expect(described_class.call("ㄐㄧㄥ ㄙㄨㄥˇ", "jīng")).to(be_nil)
    expect(described_class.call("ㄇㄨˋ ㄉㄧˋ", "mùdí")).to(be_nil)
    expect(described_class.call("ㄇㄨˋ", "mùdì")).to(be_nil)
    expect(described_class.call("ㄇㄨˋ ㄉㄧˋ", nil)).to(be_nil)
  end
end
