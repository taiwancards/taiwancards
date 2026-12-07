# frozen_string_literal: true

require "rails_helper"

RSpec.describe Pronunciation::Corpus::TemplateBuilder do
  let(:root) { Dir.mktmpdir }
  let(:store) { Pronunciation::TemplateStore.new(root) }
  let(:builder) { described_class.new(style: "citation") }

  def token(speaker, source, index: 0, total: 1)
    {
      "_key" => "ma1",
      "_speaker" => speaker,
      "_source" => source,
      "_index" => index,
      "_n_syllables" => total,
      "_file" => "#{speaker}-#{SecureRandom.hex(4)}"
    }
  end

  def write(rows, donors: [])
    File.write(
      File.join(root, "test_split.json"),
      JSON.generate("held_out_speakers" => %w[stranger], "donor_speakers" => donors)
    )
    File.write(File.join(root, "tokens", "ma1.jsonl"), rows.map { |row| JSON.generate(row) }.join("\n"))
    Pronunciation::Corpus::Tokens.reset!
  end

  before do
    allow(Pronunciation::TemplateStore).to(receive(:instance).and_return(store))
    Dir.mkdir(File.join(root, "tokens"))
    allow(Pronunciation::Acoustic::Templates).to(receive(:build)) { |_key, rows, _meta, **|
      {"provenance" => {"n_tokens" => rows.length}}
    }
    allow(Pronunciation::Corpus::VotNorms).to(receive(:for_rows).and_return(:own))
  end

  after do
    Pronunciation::Corpus::Tokens.reset!
    FileUtils.remove_entry(root, true)
  end

  it "builds from the dictionary voice alone when it has enough of its own" do
    write(Array.new(3) { token("moe_tw", "moe_char") } + [token("cns_f", "cns_voice")])

    builder.build("ma1")

    only_dictionary = satisfy { |rows| rows.map { |row| row["_source"] }.uniq == ["moe_char"] }
    expect(Pronunciation::Acoustic::Templates).to(
      have_received(:build).with("ma1", only_dictionary, anything, any_args)
    )
  end

  it "keeps every studio voice when the dictionary voice is too thin" do
    write([token("moe_tw", "moe_char"), token("cns_f", "cns_voice"), token("cns_m", "cns_voice")])

    expect(builder.build("ma1").last.dig("provenance", "n_tokens")).to(eq(3))
  end

  it "never builds from the voices the report scores" do
    write(Array.new(8) { token("stranger", "common_voice", index: 1, total: 2) })

    expect(builder.build("ma1")).to(be_nil)
  end

  it "never builds from voices that only lend context cells" do
    write(Array.new(8) { |i| token("cv#{i % 4}", "common_voice", index: 1, total: 2) }, donors: %w[cv0 cv1 cv2 cv3])

    expect(builder.build("ma1")).to(be_nil)
  end
end
