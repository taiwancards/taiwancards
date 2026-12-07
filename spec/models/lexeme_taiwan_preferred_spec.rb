# frozen_string_literal: true

require "rails_helper"

RSpec.describe Lexeme, ".taiwan_preferred" do
  it "sets aside the China word of a pair whose China side is not everyday Taiwanese" do
    create(:lexeme, kind: :word, text: "腳踏車", data: {"china" => "自行車", "china_everyday" => false})
    china = create(:lexeme, kind: :word, text: "自行車")

    expect(described_class.taiwan_preferred).not_to(include(china))
  end

  it "keeps the China word of a pair when it is everyday Taiwanese as well" do
    create(:lexeme, kind: :word, text: "逗陣", data: {"china" => "一起"})
    together = create(:lexeme, kind: :word, text: "一起")

    expect(described_class.taiwan_preferred).to(include(together))
  end

  it "reads the pair from a page entry too" do
    create(:lexeme, kind: :word, text: "捷運", data: {"page" => {"china" => "地鐵", "china_everyday" => false}})
    subway = create(:lexeme, kind: :word, text: "地鐵")

    expect(described_class.taiwan_preferred).not_to(include(subway))
  end
end
