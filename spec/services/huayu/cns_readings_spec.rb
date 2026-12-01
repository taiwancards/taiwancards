# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CnsReadings do
  let(:root) { Pathname(Dir.mktmpdir) }

  before do
    root.join("CNS2UNICODE_Unicode_BMP.txt").write("﻿1-4421\t4E00\n3-6570\t7853\n")
    root.join("CNS2UNICODE_Unicode_15.txt").write("15-3141\t2546E\n")
    root
      .join("CNS_phonetic.txt")
      .write("1-4421\tㄧ\n1-4421\tㄧˊ\n3-6570\tㄌㄠˇ\n15-3141\tㄍㄨˇ\n15-3141\tㄍㄨˇ\n")
    root.join("CNS_pinyin_2.txt").write("ㄧ\tyī\tyī\n ㄧˊ\tyí\tyí\nㄌㄠˇ\tlǎo\tlǎo\nㄍㄨˇ\tgǔ\tgǔ\n")
  end

  after { FileUtils.rm_rf(root) }

  it "gives the 全字庫 readings of the asked characters, with pinyin, in table order and without repeats" do
    expect(described_class.new(root:).call(%w[一 硓 𥑮 二])).to(
      eq(
        "一" => [{"pinyin" => "yī", "zhuyin" => "ㄧ"}, {"pinyin" => "yí", "zhuyin" => "ㄧˊ"}],
        "硓" => [{"pinyin" => "lǎo", "zhuyin" => "ㄌㄠˇ"}],
        "𥑮" => [{"pinyin" => "gǔ", "zhuyin" => "ㄍㄨˇ"}]
      )
    )
  end

  it "gives nothing when the tables are absent" do
    root.join("CNS_phonetic.txt").delete

    expect(described_class.new(root:).call(%w[硓])).to(eq({}))
  end
end
