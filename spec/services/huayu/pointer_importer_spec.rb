# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::PointerImporter do
  let(:scratch) { Pathname(Dir.mktmpdir) }
  let(:store) { Huayu::WordPointerStore }

  before do
    allow(store).to(receive(:path).and_return(scratch.join("word_pointers.jsonl")))
    allow(Huayu::WordRejectStore).to(receive(:path).and_return(scratch.join("word_rejects.jsonl")))
  end

  after { scratch.rmtree }

  def listed(text, equivalents, share)
    store.append([store::Entry.new(text:, zhuyin: "ㄋㄚˇㄦ", pinyin: "nǎr", equivalents:, share:)])
  end

  def import = described_class.new(io: StringIO.new).call

  it "writes a pointer with its reading and Taiwanese equivalents and nothing else" do
    listed("哪兒", %w[哪裡], 8.46)

    import
    pointer = Lexeme.pointer.find_by!(text: "哪兒")

    expect(pointer.readings).to(eq({"zhuyin" => "ㄋㄚˇㄦ", "pinyin" => "nǎr"}))
    expect(pointer.pointer_equivalents).to(eq(%w[哪裡]))
    expect(pointer.pointer_mark).to(eq("rare"))
    expect(pointer.meanings).to(be_empty)
    expect(pointer.senses).to(be_empty)
  end

  it "replaces a full entry of the same text, its cards included" do
    listed("一點兒", %w[一點], 1.03)
    word = create(:lexeme, kind: :word, text: "一點兒", meanings: {"en" => "a little"})
    LexemeMemory.create!(user: create(:user), lexeme: word, facet: :recognition, activated_at: Time.current)

    expect(import).to(include(replaced: 1, written: 1))
    expect(Lexeme.exists?(word.id)).to(be(false))
    expect(LexemeMemory.where(lexeme_id: word.id)).to(be_empty)
    expect(Lexeme.pointer.find_by!(text: "一點兒").pointer_mark).to(eq("almost_unused"))
  end

  it "marks a word of China as such instead of by its share" do
    listed("信息", %w[訊息 資訊], 5.06)

    import

    expect(Lexeme.pointer.find_by!(text: "信息").pointer_mark).to(eq("china"))
  end

  it "drops a pointer that is no longer listed and writes nothing on a second run" do
    listed("這兒", %w[這裡], 6.18)
    Lexeme.create!(kind: :pointer, text: "那兒", readings: {"zhuyin" => "ㄋㄚˋㄦ"})

    expect(import).to(include(dropped: 1, written: 1))
    expect(import).to(include(dropped: 0, written: 0, replaced: 0))
    expect(Lexeme.pointer.pluck(:text)).to(eq(%w[這兒]))
  end

  it "refuses a text that is listed both as pointer and as rejected" do
    listed("大夥兒", %w[大家], 0.52)
    Huayu::WordRejectStore.append([Huayu::WordRejectStore::Entry.new(text: "大夥兒", reason: "off_taiwan")])

    expect { import }.to(raise_error(ArgumentError, /大夥兒/))
  end

  it "stays apart from the segmenter vocabulary and from the China cleanup" do
    listed("哪兒", %w[哪裡], 8.46)
    import
    Huayu::TextAnalyzer.reset_vocabulary!

    expect(Huayu::TextAnalyzer.vocabulary[:words]).not_to(include("哪兒"))
    expect(Huayu::ChinaVocabularyPurge.new(io: StringIO.new).drift?).to(be(false))
  end
end
