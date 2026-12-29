# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::SentenceWordLinker do
  def sentence!(text, segments)
    create(:lexeme, :sentence, text:, segments:)
  end

  def linked(sentence)
    SentenceWord.where(sentence:).map { |row| row.lexeme.text }
  end

  def link!
    described_class.new(io: StringIO.new).call
  end

  it "links a sentence written with the other spelling to the entry that exists" do
    independence = Lexeme.create!(kind: :word, text: "臺灣獨立")
    Lexeme.create!(kind: :character, text: "台")
    sentence = sentence!("他們主張台灣獨立。", %w[他們 主張 台灣獨立])

    link!

    expect(SentenceWord.where(sentence:, lexeme: independence)).to(exist)
    expect(linked(sentence)).not_to(include("台"))
  end

  it "gives a one-character example to the word, not to the character of the same spelling" do
    word = Lexeme.create!(kind: :word, text: "是")
    character = Lexeme.create!(kind: :character, text: "是")
    sentence = sentence!("我們住的地方是臺北縣。", %w[我們 住 的 地方 是 臺北縣])

    link!

    expect(SentenceWord.where(sentence:, lexeme: word)).to(exist)
    expect(SentenceWord.where(sentence:, lexeme: character)).not_to(exist)
  end

  it "links one sentence to one entry when it writes the word both ways" do
    beer = Lexeme.create!(kind: :word, text: "台啤")
    sentence = sentence!("先喝台啤再喝臺啤。", %w[先 喝 台啤 再 喝 臺啤])

    link!

    expect(SentenceWord.where(sentence:, lexeme: beer).count).to(eq(1))
  end

  it "leaves out a sentence listed as misleading for the word" do
    talent = Lexeme.create!(kind: :word, text: "人才")
    needed = Lexeme.create!(kind: :word, text: "努力")
    text = "努力的人才會成功。"
    allow(described_class::EXCLUSIONS).to(receive(:value).and_return({"人才" => [text]}))
    sentence = sentence!(text, %w[努力 的 人才 會 成功])

    link!

    expect(SentenceWord.where(sentence:, lexeme: needed)).to(exist)
    expect(SentenceWord.where(sentence:, lexeme: talent)).not_to(exist)
  end

  it "links a listed phrase that the segmentation splits or holds inside a longer word" do
    calm = Lexeme.create!(kind: :word, text: "保持冷靜")
    bag = Lexeme.create!(kind: :word, text: "避難包")
    allow(described_class::PHRASES).to(receive(:value).and_return({"保持冷靜" => true, "避難包" => true}))
    sentence = sentence!("保持冷靜，拿起緊急避難包。", %w[保持 冷靜 拿起 緊急避難包])
    other = sentence!("天氣冷靜靜地下雨。", %w[天氣 冷 靜靜 地 下雨])

    link!

    expect(SentenceWord.where(sentence:).pluck(:lexeme_id)).to(include(calm.id, bag.id))
    expect(SentenceWord.where(sentence: other, lexeme: [calm, bag])).not_to(exist)
  end

  it "links an ambiguous phrase only to the sentences chosen for it" do
    valley = Lexeme.create!(kind: :word, text: "天祥")
    allow(described_class::PHRASES).to(receive(:value).and_return({"天祥" => ["我們在天祥休息。"]}))
    place = sentence!("我們在天祥休息。", %w[我們 在 天 祥 休息])
    person = sentence!("文天祥是忠臣。", %w[文天祥 是 忠臣])

    link!

    expect(SentenceWord.where(sentence: place, lexeme: valley)).to(exist)
    expect(SentenceWord.where(sentence: person, lexeme: valley)).not_to(exist)
  end

  it "links a word only where its required context is met" do
    ability = Lexeme.create!(kind: :word, text: "才能")
    allow(described_class::EXCLUSIONS).to(receive(:value).and_return({"才能" => "才能(?:[，。]|出眾)"}))
    noun = sentence!("他的才能出眾。", %w[他 的 才能 出眾])
    adverb = sentence!("努力才能成功。", %w[努力 才能 成功])

    link!

    expect(SentenceWord.where(sentence: noun, lexeme: ability)).to(exist)
    expect(SentenceWord.where(sentence: adverb, lexeme: ability)).not_to(exist)
  end

  it "still reads a word with no entry in either spelling character by character" do
    north = Lexeme.create!(kind: :character, text: "北")
    sentence = sentence!("我們住在臺北縣。", %w[我們 住 在 臺北縣])

    link!

    expect(SentenceWord.where(sentence:, lexeme: north)).to(exist)
  end
end
