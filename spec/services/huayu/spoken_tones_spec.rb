# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::SpokenTones do
  def said(text, zhuyin, pinyin)
    described_class.plain(described_class.call(text, {"zhuyin" => zhuyin, "pinyin" => pinyin}))
  end

  it "shows a third tone before a third tone as a second tone, with the dictionary tone kept beside it" do
    reading = described_class.call("很好", {"zhuyin" => "ㄏㄣˇ ㄏㄠˇ", "pinyin" => "hěnhǎo"})

    expect(reading).to(eq("zhuyin" => "ㄏㄣˊ\u2063ˇ ㄏㄠˇ", "pinyin" => "hén\u2063ˇhǎo"))
    expect(described_class.parts(reading["pinyin"])).to(eq([["hén", false], ["ˇ", true], ["hǎo", false]]))
  end

  it "raises every third tone of a chain but the last, as the grader does" do
    expect(said("我也很想", "ㄨㄛˇ ㄧㄝˇ ㄏㄣˇ ㄒㄧㄤˇ", "wǒ yě hěn xiǎng"))
      .to(eq("zhuyin" => "ㄨㄛˊ ㄧㄝˊ ㄏㄣˊ ㄒㄧㄤˇ", "pinyin" => "wó yé hén xiǎng"))
    expect(said("好，我走", "ㄏㄠˇ ㄨㄛˇ ㄗㄡˇ", "hǎo wǒ zǒu")["pinyin"]).to(eq("hǎo wó zǒu"))
  end

  it "marks 一 and 不 with their citation tone beside the spoken one" do
    expect(described_class.call("一起", {"zhuyin" => "ㄧ ㄑㄧˇ"})["zhuyin"]).to(eq("ㄧˋ\u2063ˉ ㄑㄧˇ"))
    expect(described_class.call("不是", {"zhuyin" => "ㄅㄨˋ ㄕˋ"})["zhuyin"]).to(eq("ㄅㄨˊ\u2063ˋ ㄕˋ"))
  end

  it "leaves an unchanged reading untouched" do
    expect(described_class.call("好人", {"zhuyin" => "ㄏㄠˇ ㄖㄣˊ"})).to(eq("zhuyin" => "ㄏㄠˇ ㄖㄣˊ"))
  end

  it "keeps the 一 and 不 form alone for search and typing" do
    expect(described_class.yi_bu("一起很好", {"zhuyin" => "ㄧ ㄑㄧˇ ㄏㄣˇ ㄏㄠˇ"})["zhuyin"]).to(
      eq("ㄧˋ ㄑㄧˇ ㄏㄣˇ ㄏㄠˇ")
    )
  end

  it "restores the dictionary tone of a marked syllable" do
    expect(described_class.base("ㄏㄣˊ\u2063ˇ ㄏㄠˇ")).to(eq("ㄏㄣˇ ㄏㄠˇ"))
    expect(described_class.base("wó\u2063ˇ yé\u2063ˇ bù zhīdào")).to(eq("wǒ yě bù zhīdào"))
    expect(described_class.base("yí\u2063ˉdìng")).to(eq("yīdìng"))
  end
end
