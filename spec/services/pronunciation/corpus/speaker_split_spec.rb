# frozen_string_literal: true

require "rails_helper"

RSpec.describe Pronunciation::Corpus::SpeakerSplit do
  let(:root) { Dir.mktmpdir }
  let(:store) { Pronunciation::TemplateStore.new(root) }
  let(:voices) { Array.new(40) { |i| "speaker#{i}" } }

  before do
    FileUtils.mkdir_p(File.join(root, "corpus_cv"))
    tokens = {"ma1" => voices.map { |speaker| {"speaker" => speaker} }}
    File.write(File.join(root, "corpus_cv", "tokens.json"), JSON.generate("tokens" => tokens))
    File.write(File.join(root, "test_split.json"), JSON.generate("test" => %w[ma1]))
  end

  after do
    Pronunciation::Corpus::Tokens.reset!
    FileUtils.remove_entry(root, true)
  end

  it "splits the Common Voice speakers into lenders and strangers, the same way every time" do
    described_class.new(store: store, io: nil).write!
    split = JSON.parse(File.read(File.join(root, "test_split.json")))

    expect(split["donor_speakers"] & split["held_out_speakers"]).to(be_empty)
    expect((split["donor_speakers"] + split["held_out_speakers"]).sort).to(eq(voices.sort))
    expect(split["donor_speakers"]).not_to(be_empty)
    expect(split["held_out_speakers"]).not_to(be_empty)
    expect(split["test"]).to(eq(%w[ma1]))
    expect(described_class.new(store: store, io: nil).call.first).to(eq(split["donor_speakers"]))
  end
end
