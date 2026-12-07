# frozen_string_literal: true

require "rails_helper"

RSpec.describe Pronunciation::Corpus::ContextNorms do
  let(:root) { Dir.mktmpdir }
  let(:store) { Pronunciation::TemplateStore.new(root) }
  let(:points) { Pronunciation::Acoustic::Features::TONE_POINTS }

  def recording(speaker, file, lift)
    Array.new(2) do |index|
      {
        "_key" => "ma1",
        "_speaker" => speaker,
        "_file" => file,
        "_index" => index,
        "_n_syllables" => 2,
        "tone_curve" => Array.new(points, lift)
      }
    end
  end

  def norms(rows, donors:)
    File.write(
      File.join(root, "test_split.json"),
      JSON.generate("held_out_speakers" => %w[stranger], "donor_speakers" => donors)
    )
    File.write(File.join(root, "tokens", "ma1.jsonl"), rows.map { |row| JSON.generate(row) }.join("\n"))
    Pronunciation::Corpus::Tokens.reset!
    described_class.new(store: store, io: nil).call["curves"]
  end

  before do
    stub_const("#{described_class}::MIN_CELL", 3)
    allow(Pronunciation::TemplateStore).to(receive(:instance).and_return(store))
    FileUtils.mkdir_p(File.join(root, "tokens"))
    FileUtils.mkdir_p(File.join(root, "templates", "taiwan"))
    template = {"tone_contour" => {"center" => Array.new(points, 0.0)}, "voiced_ms" => {"median" => 200.0}}
    File.write(File.join(root, "templates", "taiwan", "ma1.json"), JSON.generate(template))
  end

  after do
    Pronunciation::Corpus::Tokens.reset!
    FileUtils.remove_entry(root, true)
  end

  it "tops up a cell the studio voices leave short from the lent voices" do
    rows = recording("moe_tw", "a", 1.0) + recording("lender", "b", 2.0) + recording("lender", "c", 3.0)

    expect(norms(rows, donors: %w[lender])["1,1,0"].first).to(eq(2.0))
  end

  it "keeps a cell the studio voices fill to themselves" do
    rows = Array.new(3) { |i| recording("moe_tw", "a#{i}", 1.0) }.flatten + recording("lender", "b", 9.0)

    expect(norms(rows, donors: %w[lender])["1,1,0"].first).to(eq(1.0))
  end

  it "never lets the voices the report scores into a cell" do
    rows = recording("moe_tw", "a", 1.0) + recording("stranger", "b", 2.0) + recording("stranger", "c", 3.0)

    expect(norms(rows, donors: [])).to(be_empty)
  end
end
