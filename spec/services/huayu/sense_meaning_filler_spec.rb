# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::SenseMeaningFiller do
  let(:source) do
    ContentSource.create!(
      slug: "moe_concised",
      license_commercial: true,
      name: "MOE",
      attribution: "MOE.",
      enabled: true,
      enabled_for_admins: true
    )
  end

  def sense_for(text, definitions, meanings: {"en" => "one; single", "ru" => "один"})
    lexeme = create(:lexeme, kind: :word, text:, meanings:)
    definitions.each_with_index do |definition, index|
      lexeme.senses.create!(position: index, gloss_zh: definition, content_source: source)
    end

    lexeme
  end

  it "copies the whole-word meaning onto a lexeme that has exactly one sense" do
    lexeme = sense_for("測試", ["試驗。"])

    described_class.new(io: StringIO.new).call

    expect(lexeme.senses.first.reload.meanings).to(eq({"en" => "one; single", "ru" => "один"}))
  end

  it "leaves a multi-sense lexeme alone, since the flat gloss mixes its senses" do
    lexeme = sense_for("多義", ["第一義。", "第二義。"])

    described_class.new(io: StringIO.new).call

    expect(lexeme.senses.map { |sense| sense.reload.meanings }).to(all(eq({})))
  end

  it "matches a stored translation whose Chinese definition still carries the Ministry numbering" do
    lexeme = sense_for("母親", ["稱謂。對媽媽的稱呼。", "比喻孕育的根源。"])
    store = Rails.root.join("tmp/spec-sense-glosses-numbering.jsonl")
    store.write(
      JSON.generate({word: "母親", zh: "2.比喻孕育的根源。", en: "source, origin", ru: "источник"})
    )
    stub_const("#{Huayu::SenseGlossStore}::PATH", store)

    described_class.new(io: StringIO.new).call

    expect(lexeme.senses.map { |sense| sense.reload.meaning("en") }).to(eq([nil, "source, origin"]))
  ensure
    store&.delete if store&.exist?
  end

  it "applies our own stored translations, matching by word and Chinese definition" do
    lexeme = sense_for("多義", ["第一義。", "第二義。"])
    store = Rails.root.join("tmp/spec-sense-glosses.jsonl")
    store.write(
      [
        {word: "多義", zh: "第一義。", en: "first sense", ru: "первое значение"},
        {word: "多義", zh: "第二義。", en: "second sense", ru: "второе значение"},
        {word: "多義", zh: "нет такого толкования", en: "stale", ru: "устарело"}
      ].map { |row| JSON.generate(row) }.join("\n")
    )
    stub_const("#{Huayu::SenseGlossStore}::PATH", store)

    result = described_class.new(io: StringIO.new).call

    expect(result[:stored]).to(eq(2))
    expect(lexeme.senses.map { |sense| sense.reload.meaning("ru") }).to(
      eq(["первое значение", "второе значение"])
    )
  ensure
    store&.delete if store&.exist?
  end

  def store_with(name, rows)
    store = Rails.root.join("tmp/spec-sense-glosses-#{name}.jsonl")
    store.write(rows.map { |row| JSON.generate(row) }.join("\n"))
    stub_const("#{Huayu::SenseGlossStore}::PATH", store)
    store
  end

  it "refreshes a single sense whose copy went stale after the entry was corrected" do
    lexeme = sense_for("測試", ["試驗。"])
    described_class.new(io: StringIO.new).call
    lexeme.update!(meanings: {"en" => "test; trial", "ru" => "испытание"})

    result = described_class.new(io: StringIO.new).call

    expect(result).to(eq({copied: 1, stored: 0}))
    expect(lexeme.senses.first.reload.meanings).to(eq({"en" => "test; trial", "ru" => "испытание"}))
  end

  it "never empties a sense side when that side of the entry is blank" do
    lexeme = sense_for("測試", ["試驗。"])
    described_class.new(io: StringIO.new).call
    lexeme.update!(meanings: {"en" => "test; trial", "ru" => ""})

    described_class.new(io: StringIO.new).call

    expect(lexeme.senses.first.reload.meanings).to(eq({"en" => "test; trial", "ru" => "один"}))
  end

  it "keeps the stored translation on a single-sense lexeme while the other side follows the entry" do
    lexeme = sense_for("單義", ["唯一義。"])
    store = store_with("single", [{word: "單義", zh: "唯一義。", en: "our own sense", ru: ""}])
    described_class.new(io: StringIO.new).call
    lexeme.update!(meanings: {"en" => "one; single", "ru" => "единственный"})

    described_class.new(io: StringIO.new).call

    expect(lexeme.senses.first.reload.meanings).to(eq({"en" => "our own sense", "ru" => "единственный"}))
  ensure
    store&.delete if store&.exist?
  end

  it "preserves the other locale keys of a sense when the entry or the store rewrites it" do
    single = sense_for("測試", ["試驗。"])
    single
      .senses
      .first
      .update!(meanings: {"en" => "stale", "ru" => "устарело", "de" => "Test", "vi" => "thử"})
    multi = sense_for("多義", ["第一義。", "第二義。"])
    multi.senses.first.update!(meanings: {"ja" => "第一", "ind" => "pertama"})
    store = store_with(
      "locales",
      [{word: "多義", zh: "第一義。", en: "first sense", ru: "первое значение"}]
    )

    described_class.new(io: StringIO.new).call

    expect(single.senses.first.reload.meanings).to(
      eq({"en" => "one; single", "ru" => "один", "de" => "Test", "vi" => "thử"})
    )
    expect(multi.senses.first.reload.meanings).to(
      eq({"en" => "first sense", "ru" => "первое значение", "ja" => "第一", "ind" => "pertama"})
    )
  ensure
    store&.delete if store&.exist?
  end

  it "writes nothing on a second run, including a single sense the store translates" do
    copied = sense_for("測試", ["試驗。"])
    owned = sense_for(
      "單義",
      ["唯一義。"],
      meanings: {"en" => "entry gloss", "ru" => "словарная статья"}
    )
    store = store_with(
      "idempotent",
      [{word: "單義", zh: "唯一義。", en: "our own sense", ru: "наше значение"}]
    )

    first = described_class.new(io: StringIO.new).call
    second = described_class.new(io: StringIO.new).call

    expect(first).to(eq({copied: 1, stored: 1}))
    expect(second).to(eq({copied: 0, stored: 0}))
    expect(copied.senses.first.reload.meanings).to(eq({"en" => "one; single", "ru" => "один"}))
    expect(owned.senses.first.reload.meanings).to(eq({"en" => "our own sense", "ru" => "наше значение"}))
  ensure
    store&.delete if store&.exist?
  end

  it "never copies a headline that a page owns into the only sense" do
    lexeme = sense_for("安康", ["安好健康。"], meanings: {"en" => "Ankang (MRT station)"})
    lexeme.update!(sources: ["Taiwan everyday"])

    described_class.new(io: StringIO.new).call

    expect(lexeme.senses.first.reload.meanings).to(eq({}))
  end

  it "copies the dictionary headline of a homonym into its only sense" do
    lexeme = sense_for("安康", ["安好健康。"], meanings: {"en" => "safe and sound"})
    lexeme.update!(
      sources: ["Taiwan everyday"],
      data: {"page" => {"meanings" => {"en" => "Ankang (MRT station)"}}}
    )

    described_class.new(io: StringIO.new).call

    expect(lexeme.senses.first.reload.meanings).to(eq({"en" => "safe and sound"}))
  end
end
