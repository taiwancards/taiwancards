# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CharacterSheetPdfs do
  before do
    SharedAssets.forget_stamps!
    allow(described_class::DATA).to(
      receive(:value).and_return(
        "1" => {"ru" => {"zhuyin" => {"file" => "ab/one.pdf"}, "pinyin" => {"file" => "cd/two.pdf"}}}
      )
    )
  end

  it "gives the address of every ready file of a level in a language" do
    expect(described_class.urls(1, :ru).transform_values { |url| url[%r{/sheets/.*}] }).to(
      eq("zhuyin" => "/sheets/ab/one.pdf", "pinyin" => "/sheets/cd/two.pdf")
    )
  end

  it "has none where nothing was built" do
    expect(described_class.urls(1, :de)).to(eq({}))
    expect(described_class.urls(2, :ru)).to(eq({}))
  end
end
