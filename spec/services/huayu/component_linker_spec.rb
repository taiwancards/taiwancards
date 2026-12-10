# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::ComponentLinker do
  let(:linker) { described_class.new(io: StringIO.new) }

  before do
    %w[攝 影 師].each { |char| Lexeme.create!(kind: :character, text: char) }
  end

  it "links a newly added word to its characters in order" do
    word = Lexeme.create!(kind: :word, text: "攝影師")

    expect(linker.drift?).to(be(true))
    linker.call

    expect(LexemeLink.where(parent: word).order(:position).map { |link| link.child.text }).to(eq(%w[攝 影 師]))
    expect(described_class.new(io: StringIO.new).drift?).to(be(false))
  end

  it "reports no drift when every character of every word is linked" do
    Lexeme.create!(kind: :word, text: "攝影")
    linker.call

    expect(described_class.new(io: StringIO.new).drift?).to(be(false))
  end
end
