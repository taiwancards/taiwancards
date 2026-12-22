# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::StarterTrack do
  before { described_class.reset! }

  after { described_class.reset! }

  let(:marks) { %w[ˊ ˇ ˋ ˙] }
  let(:alphabet) {
    (Huayu::Zhuyin::INITIALS.values + Huayu::Zhuyin::FINALS.values.select { |symbol| symbol.length == 1 }).uniq
  }

  it "introduces every zhuyin symbol exactly once" do
    introduced = described_class.lessons.flat_map(&:symbols)

    expect(introduced).to(match_array(alphabet))
  end

  it "keeps every lesson short and every word glossed in both interface languages" do
    described_class.lessons.each do |lesson|
      expect(lesson.symbols.size).to(be <= 5, "#{lesson.slug} introduces too many symbols")
      expect(lesson.words.size).to(be_between(3, 7), "#{lesson.slug} has #{lesson.words.size} words")
      lesson.words.each { |word| expect(word.glosses.keys).to(include("en", "ru"), "#{word.zh} lacks a gloss") }
      expect(lesson.title_for(:en)).to(be_present)
      expect(lesson.title_for(:ru)).to(be_present)
    end
  end

  it "opens every lesson with a promise and its phrase in all six languages, and with the minutes it takes" do
    lengths = described_class.lessons.to_h { |lesson| [lesson.slug, [lesson.steps, lesson.minutes]] }

    described_class.lessons.each do |lesson|
      Locales::STORED.each do |locale|
        expect(lesson.promise[locale]).to(be_present, "#{lesson.slug} #{locale}")
        expect(lesson.phrase.translations[locale]).to(be_present, "#{lesson.slug} #{locale}")
      end
    end

    expect(lengths).to(include("hello" => [16, 5], "six-to-ten" => [24, 7], "metro" => [17, 5]))
    expect(lengths.values.map(&:last)).to(all(be_between(5, 7)))
  end

  it "splits a gloss into its meanings, without case and brackets" do
    expect(described_class.meanings("Reis; Mahlzeit, Essen (warm)")).to(eq(Set["reis", "mahlzeit", "essen"]))
    expect(described_class.meanings("駅、停留所／バス停；駅前（口語）")).to(
      eq(Set["駅", "停留所", "バス停", "駅前"])
    )
  end

  it "offers four meanings for every word in all six languages and none that shares a part with the right one" do
    I18n.available_locales.product(described_class.lessons).each do |locale, lesson|
      lesson.words.product([lesson.number, 1, 2]).each do |word, seed|
        choices = described_class.choices(lesson, word, locale:, count: 4, random: Random.new(seed))
        right = described_class.meanings(choices.fetch(word.zh))
        shared = choices.except(word.zh).select { |_zh, gloss| right.intersect?(described_class.meanings(gloss)) }

        expect(choices.size).to(eq(4), "#{locale} #{lesson.slug} #{word.zh}")
        expect(shared).to(be_empty, "#{locale} #{lesson.slug} #{word.zh}: #{shared}")
      end
    end
  end

  it "finds a card for every word of the track, whatever kind of dictionary entry holds it" do
    kinds = Huayu::StarterTrack::LOOKUP_KINDS
    texts = described_class.lessons.flat_map(&:words).map(&:zh).uniq
    texts.each_with_index do |text, index|
      create(:lexeme, kind: kinds[index % kinds.size], text:, readings: {"pinyin" => "a"})
      create(:lexeme, kind: :phrase, text:, readings: {})
    end

    found = described_class.lexemes_for(described_class.lessons.flat_map(&:words))

    expect(texts - found.keys).to(be_empty)
    expect(found.values.map(&:kind).uniq).to(match_array(kinds))
  end

  it "spells every phrase with one zhuyin syllable per character" do
    described_class.lessons.filter_map(&:phrase).each do |phrase|
      expect(phrase.zhuyin.split.size).to(eq(phrase.zh.scan(/\p{Han}/).size), phrase.zh)
      expect(phrase.zhuyin.delete("#{marks.join} ").chars).to(all(satisfy { |symbol| alphabet.include?(symbol) }))
    end
  end
end
