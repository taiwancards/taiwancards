# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::PinyinSpelling do
  before { allow(described_class::BREAKS).to(receive(:value).and_return(["百聞 不如 一見", "高爾夫 球"])) }

  it "joins the syllables of a word" do
    expect(described_class.call("烏龜", "wū guī")).to(eq("wūguī"))
    expect(described_class.call("高麗菜", "gāo lì cài")).to(eq("gāolìcài"))
  end

  it "splits four syllables into pairs and follows the listed breaks" do
    expect(described_class.call("百貨公司", "bǎi huò gōng sī")).to(eq("bǎihuò gōngsī"))
    expect(described_class.call("高爾夫球", "gāo ěr fū qiú")).to(eq("gāo'ěrfū qiú"))
    expect(described_class.call("百聞不如一見", "bǎi wén bù rú yí jiàn")).to(eq("bǎiwén bùrú yíjiàn"))
  end

  it "puts an apostrophe before a syllable that opens with a vowel" do
    expect(described_class.call("女兒", "nǚ ér")).to(eq("nǚ'ér"))
  end

  it "leaves spelled, mixed and unlisted long words alone" do
    expect(described_class.call("便利商店", "biànlì shāngdiàn")).to(eq("biànlì shāngdiàn"))
    expect(described_class.call("OK超商", "OK chāoshāng")).to(eq("OK chāoshāng"))
    expect(described_class.call("一問三不知", "yí wèn sān bù zhī")).to(eq("yí wèn sān bù zhī"))
    expect(described_class.call("的", "de")).to(eq("de"))
  end
end
