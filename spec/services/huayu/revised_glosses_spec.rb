# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::RevisedGlosses do
  before do
    allow(described_class::DATA).to(
      receive(:value).and_return({"苦命。" => {"en" => "an ill fate", "de" => "schweres Los"}, "過時的定義。" => {}})
    )
  end

  it "gives a definition in the interface language and falls back to English" do
    expect(described_class.gloss("苦命。", :de)).to(eq("schweres Los"))
    expect(described_class.gloss("苦命。", :vi)).to(eq("an ill fate"))
    expect(described_class.gloss("沒有這個定義。", :de)).to(be_nil)
  end

  it "marks a definition without any translation as withdrawn" do
    expect(described_class).to(be_withdrawn("過時的定義。"))
    expect(described_class).not_to(be_withdrawn("苦命。"))
  end
end
