# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::Naturalization do
  let(:every_question) { described_class::BANKS.flat_map { |bank| described_class.questions(bank) } }

  it "holds the whole official bank, numbered without gaps" do
    expect(described_class.questions("written").map(&:number)).to(eq((1..256).to_a))
    expect(described_class.questions("oral").map(&:number)).to(eq((1..237).to_a))
    expect(described_class.questions("written")).to(all(satisfy { |question| question.option(question.key).present? }))
    expect(described_class.topics("written").sum { |topic| topic.questions.size }).to(eq(256))
    expect(described_class.topics("oral").sum { |topic| topic.questions.size }).to(eq(237))
  end

  it "has a word division and one syllable for every character of every text" do
    words = described_class::BANK.value["words"].merge(described_class::ROUTES.value["words"])

    expect(words.keys).to(include(*every_question.flat_map(&:texts), *described_class.route_texts))
    words.each do |text, cut|
      expect(cut.map(&:first).join).to(eq(text))
      cut.each { |word, zhuyin| expect(zhuyin.split.size).to(eq(word.scan(/\p{Han}/).size), "#{word} in #{text}") }
    end
  end

  it "writes every text in six languages and names a source for every fact" do
    groups = described_class.routes + described_class.sections
    texts = groups.flat_map { |group| [group["name"], *group["items"]] } +
      described_class.steps.flat_map { |step| [step["name"], step["office"], step] } +
      described_class::BANK.value.values_at("notes", "topics").flatten

    texts.each { |text| expect(text.values_at("zh", *Locales::STORED)).to(all(be_present)) }
    (groups.flat_map { |group| group["items"] } + described_class.steps).each do |item|
      expect(item["sources"]).to(be_present)
      item["sources"].each { |key|
        expect(described_class.source(key)["url"]).to(match(%r{\Ahttps://[a-z.]+\.gov\.tw/}))
      }
    end
  end

  it "attaches the notes to questions that exist" do
    ids = described_class::BANK.value["notes"].flat_map { |note| note["questions"] }

    expect(every_question.map(&:id)).to(include(*ids))
    expect(described_class.find("written", 50).notes.sole["id"]).to(eq("arc-days"))
  end

  it "says where the printed zhuyin edition differs from the reading in context" do
    bank = described_class.questions("written").find { |question| question.text.include?("銀行") }

    expect(bank.print_differences).to(include(["行", "ㄒㄧㄥˊ", "ㄏㄤˊ"]))
  end

  it "marks twenty answers at five points and applies the three pass marks" do
    drawn = described_class.draw(random: Random.new(1))
    answers = drawn.each_with_index.to_h { |question, index|
      [question.number.to_s, (index < 13 ? question.key : 0).to_s]
    }
    mark = described_class.mark(answers)

    expect(drawn.uniq.size).to(eq(20))
    expect(mark.points).to(eq(65))
    expect(mark.missed.size).to(eq(7))
    expect(%i[ordinary other senior].map { |route| mark.passed?(route) }).to(eq([false, true, true]))
  end

  it "refuses a set of answers that is not a test" do
    expect(described_class.mark({"1" => "1"})).to(be_nil)
    expect(described_class.mark((250..269).to_h { |number| [number.to_s, "1"] })).to(be_nil)
  end
end
