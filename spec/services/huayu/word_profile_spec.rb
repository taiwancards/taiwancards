# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::WordProfile do
  let!(:source) do
    ContentSource.create!(
      slug: "spoken",
      name: "Spoken",
      license_commercial: true,
      register: :colloquial,
      enabled: true,
      enabled_for_admins: true,
      attribution: "Spoken."
    )
  end

  let!(:word) { Lexeme.create!(kind: :word, text: "朋友", meanings: {"en" => "friend", "ru" => "друг"}) }
  let!(:both_easy) do
    example("朋友一", difficulty: 100, gdex: 1, meanings: {"en" => "friend one", "ru" => "друг один"})
  end
  let!(:both_hard) do
    example("朋友二", difficulty: 900, gdex: 2, meanings: {"en" => "friend two", "ru" => "друг два"})
  end
  let!(:english_only) do
    example("朋友三", difficulty: 500, gdex: 8, meanings: {"en" => "friend three"})
  end
  let!(:untranslated_easy) { example("朋友四", difficulty: 200, gdex: 9) }
  let!(:untranslated_hard) { example("朋友五", difficulty: 800, gdex: 10) }

  def example(text, difficulty:, gdex:, meanings: {})
    sentence = Lexeme.new(kind: :sentence, text:, meanings:)
    sentence.lexeme_content_sources.build(content_source: source)
    sentence.save!

    SentenceProfile.create!(
      lexeme: sentence,
      difficulty:,
      han_length: text.scan(/\p{Han}/).length,
      registers: [ContentSource.registers[source.register]],
      source_ids: [source.id]
    )
    SentenceWord.create!(sentence:, lexeme: word, gdex:)
    sentence
  end

  def texts(locale)
    I18n.with_locale(locale) { described_class.new(word, user: nil).sentences.map(&:text) }
  end

  it "leads with the examples translated into both languages" do
    expect(texts(:ru).first(2)).to(eq([both_easy.text, both_hard.text]))
  end

  it "orders each group from simple to complex" do
    expect(texts(:ru)).to(
      eq(
        [
          both_easy.text,
          both_hard.text
        ]
      )
    )
  end

  it "regroups when the interface language changes" do
    expect(texts(:en)).to(
      eq(
        [
          both_easy.text,
          both_hard.text,
          english_only.text
        ]
      )
    )
  end

  it "puts the examples translated into the interface language above every other" do
    vietnamese = example(
      "朋友六",
      difficulty: 950,
      gdex: 0,
      meanings: {"en" => "friend six", "vi" => "người bạn thứ sáu"}
    )

    expect(texts(:vi).first).to(eq(vietnamese.text))
    expect(texts(:ru).first).to(eq(both_easy.text))
  end

  it "leaves out the untranslated examples once a word has translated ones" do
    expect(texts(:ru)).not_to(include(untranslated_easy.text, untranslated_hard.text))
  end

  it "keeps the untranslated examples of a word that has no other" do
    expect(texts(:de).length).to(eq(5))
  end

  describe "#idiom_examples" do
    let(:idiom) { create(:lexeme, kind: :word, text: "一毛不拔", data: {"chengyu_examples" => %w[甲句。 乙句。]}) }

    def examples = described_class.new(idiom, user: nil).idiom_examples

    it "shows only translated examples once there are any" do
      allow(Huayu::SenseCollocationGlosses).to(receive(:gloss)) { |text| "A sentence." if text == "乙句。" }

      expect(examples).to(eq("乙句。" => "A sentence."))
    end

    it "shows them all while none is translated" do
      allow(Huayu::SenseCollocationGlosses).to(receive(:gloss).and_return(nil))

      expect(examples.keys).to(eq(%w[甲句。 乙句。]))
    end
  end
end
