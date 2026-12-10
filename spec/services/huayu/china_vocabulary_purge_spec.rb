# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::ChinaVocabularyPurge do
  def word(text, level: nil)
    Lexeme.create!(kind: :word, text:, data: level ? {"tocfl_level" => level} : {})
  end

  it "removes erhua vocabulary that carries a curriculum level" do
    erhua = word("一點兒", level: "B1")
    described_class.new(io: StringIO.new).call
    expect(Lexeme.exists?(erhua.id)).to(be(false))
  end

  it "keeps the Taiwan standard form" do
    plain = word("一點", level: "B1")
    described_class.new(io: StringIO.new).call
    expect(Lexeme.exists?(plain.id)).to(be(true))
  end

  it "keeps words where the final character is not an erhua suffix" do
    daughter = word("女兒", level: "Novice2")
    model = word("模特兒", level: "B2")
    described_class.new(io: StringIO.new).call
    expect(Lexeme.exists?(daughter.id)).to(be(true))
    expect(Lexeme.exists?(model.id)).to(be(true))
  end

  it "removes erhua entries that carry no curriculum level" do
    stray = word("打盹兒")
    described_class.new(io: StringIO.new).call
    expect(Lexeme.exists?(stray.id)).to(be(false))
  end

  it "removes an untagged entry that is itself a China marker" do
    marker = word("信息")
    described_class.new(io: StringIO.new).call
    expect(Lexeme.exists?(marker.id)).to(be(false))
  end

  it "leaves an untagged compound that only contains a China marker for review" do
    compound = word("複印文件服務")
    result = described_class.new(io: StringIO.new).call
    expect(result[:review]).to(eq(1))
    expect(Lexeme.exists?(compound.id)).to(be(true))
  end

  it "keeps the curated Taiwan everyday entries" do
    curated = Lexeme.create!(kind: :word, text: "信息", sources: [Huayu::TaiwanEverydayImporter::SOURCE])
    described_class.new(io: StringIO.new).call
    expect(Lexeme.exists?(curated.id)).to(be(true))
  end

  context("with the reject stores") do
    let(:scratch) { Pathname(Dir.mktmpdir) }

    before do
      allow(Huayu::WordRejectStore).to(receive(:path).and_return(scratch.join("word_rejects.jsonl")))
      allow(Huayu::CollocationRejectStore).to(receive(:path).and_return(scratch.join("collocation_rejects.jsonl")))
    end

    after { scratch.rmtree }

    def listed(text, reason)
      Huayu::WordRejectStore.append([Huayu::WordRejectStore::Entry.new(text:, reason:)])
    end

    it "removes off-Taiwan rejects again after an importer brought them back, studied or not" do
      listed("國台辦", "off_taiwan")
      returned = word("國台辦")
      LexemeMemory.create!(lexeme: returned, user: nil, facet: :recognition, activated_at: Time.current)
      described_class.new(io: StringIO.new).call
      expect(Lexeme.exists?(returned.id)).to(be(false))
    end

    it "leaves rejects with other reasons to their own purge" do
      listed("改名詞", "renamed")
      renamed = word("改名詞")
      described_class.new(io: StringIO.new).call
      expect(Lexeme.exists?(renamed.id)).to(be(true))
    end
  end

  it "reports drift only while China vocabulary is present" do
    word("相片兒", level: "A1")
    purge = described_class.new(io: StringIO.new)
    expect(purge.drift?).to(be(true))
    purge.call
    expect(described_class.new(io: StringIO.new).drift?).to(be(false))
  end

  it "removes a studied entry together with its memories and reviews" do
    erhua = word("差點兒", level: "B1")
    memory = LexemeMemory.create!(lexeme: erhua, user: nil, facet: :recognition, activated_at: Time.current)
    LexemeReview.create!(
      lexeme: erhua,
      lexeme_memory: memory,
      facet: :recognition,
      rating: 3,
      reviewed_at: Time.current
    )
    result = described_class.new(io: StringIO.new).call
    expect(Lexeme.exists?(erhua.id)).to(be(false))
    expect(LexemeMemory.exists?(memory.id)).to(be(false))
    expect(LexemeReview.where(lexeme_id: erhua.id)).to(be_empty)
    expect(result[:studied]).to(eq(1))
  end

  it "reports without deleting on a dry run" do
    erhua = word("邊兒", level: "Novice2")
    result = described_class.new(io: StringIO.new).call(dry_run: true)
    expect(result[:removed]).to(eq(0))
    expect(Lexeme.exists?(erhua.id)).to(be(true))
  end
end
