# frozen_string_literal: true

require "rails_helper"

RSpec.describe Pronunciation::Corpus::VotNorms do
  let(:root) { Dir.mktmpdir }
  let(:store) { Pronunciation::TemplateStore.new(root) }

  def token(vot, reliable)
    {
      "_key" => "ba1",
      "_speaker" => "moe_tw",
      "_index" => 0,
      "_n_syllables" => 1,
      "vot_ms" => vot,
      "vot_reliable" => reliable
    }
  end

  before do
    Pronunciation::Corpus::Tokens.reset!
    allow(Pronunciation::TemplateStore).to(receive(:instance).and_return(store))
    Dir.mkdir(File.join(root, "tokens"))
    File.write(
      File.join(root, "tokens", "ba1.jsonl"),
      [token(12.0, true), token(14.0, true), token(1.0, false), token(0.0, false)]
        .map { |row| JSON.generate(row) }
        .join("\n")
    )
  end

  after do
    Pronunciation::Corpus::Tokens.reset!
    FileUtils.remove_entry(root, true)
  end

  it "pools only the onsets a template would trust, not the truncated bursts" do
    expect(described_class.gather(%w[ba1], Pronunciation::Corpus::Tokens::TAIWAN)).to(eq("b" => [12.0, 14.0]))
  end
end
