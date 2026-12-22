# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::UsageNotes do
  before { described_class.reset! }

  after { described_class.reset! }

  it "returns the note of the reader's language" do
    expect(described_class.for("一會兒", "ru")).to(include("等一下"))
    expect(described_class.for("一會兒", "id")).to(include("等一下"))
  end

  it "returns nothing for a word without a note" do
    expect(described_class.for("學校", "en")).to(be_nil)
  end

  it "writes every note in all six languages" do
    described_class.data.each do |text, notes|
      expect(notes.keys).to(match_array(Locales::STORED), text)
      expect(notes.values).to(all(be_present), text)
    end
  end
end
