# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::MedicalTermImporter do
  let(:path) { Rails.root.join("tmp/medical_term_importer_spec.json") }

  def entry(text, section, extra = {})
    {
      "text" => text,
      "section" => section,
      "pinyin" => "cèshì",
      "en" => "test term",
      "ru" => "проверочный термин",
      "ind" => "istilah uji"
    }.merge(extra)
  end

  def import(*entries)
    path.write(entries.to_json)
    described_class.new(path:).call
  end

  def lexeme(text) = Lexeme.find_by!(kind: :word, text:)

  def listed = Collection.curated.find_by!(kind: :medicine, name: described_class::COLLECTION).ordered_lexeme_ids

  after { path.delete if path.exist? }

  it "adds a term with its Taiwanese reading, every gloss and its section" do
    expect(import(entry("測試髓甲", "bones")).created).to(eq(1))

    term = lexeme("測試髓甲")
    expect(term.readings).to(eq("pinyin" => "cèshì", "zhuyin" => "ㄘㄜˋ ㄕˋ"))
    expect(term.meanings).to(eq("en" => "test term", "ru" => "проверочный термин", "ind" => "istilah uji"))
    expect(term.data).to(include("med" => {"category" => "bones"}, "attribution" => "國家教育研究院"))
    expect(listed).to(eq([term.id]))
  end

  it "points a secondary form to the usual one" do
    import(entry("測試髓乙", "nerves", "standard" => "測試髓丙"), entry("測試髓丙", "nerves"))

    expect(lexeme("測試髓乙").data["med"]).to(eq("category" => "nerves", "standard" => "測試髓丙"))
  end

  it "gives a word the dictionary already has only a place in the section" do
    create(:lexeme, kind: :word, text: "測試髓丁", meanings: {"en" => "own gloss"}, sources: ["TOCFL"])

    expect(import({"text" => "測試髓丁", "section" => "tests"}).created).to(eq(0))

    term = lexeme("測試髓丁")
    expect(term.meanings).to(eq("en" => "own gloss"))
    expect(term.sources).to(eq(["TOCFL"]))
    expect(term.data["med"]).to(eq("category" => "tests"))
    expect(listed).to(eq([term.id]))
  end

  it "leaves the practical words of the medicine page where they are" do
    create(:lexeme, kind: :word, text: "測試髓戊", data: {"med" => {"category" => "symptoms", "tier" => 1}})

    import(entry("測試髓戊", "pathology"))

    expect(lexeme("測試髓戊").data["med"]).to(eq("category" => "symptoms", "tier" => 1))
    expect(listed).to(be_empty)
  end

  it "refreshes its own terms, follows the order of the file and unlists what left it" do
    import(entry("測試髓己", "drugs"), entry("測試髓庚", "drugs"), entry("測試髓辛", "drugs"))
    result = import(entry("測試髓庚", "drugs", "en" => "better gloss"), entry("測試髓己", "drugs"))

    expect(result).to(have_attributes(created: 0, updated: 1))
    expect(lexeme("測試髓庚").meanings["en"]).to(eq("better gloss"))
    expect(listed).to(eq([lexeme("測試髓庚").id, lexeme("測試髓己").id]))
    expect(lexeme("測試髓辛").data).not_to(have_key("med"))
  end

  it "ships only known sections, complete glosses and usual forms that exist" do
    rows = JSON.parse(described_class::PATH.read)
    texts = rows.pluck("text")
    fresh = rows.select { |row| row["pinyin"] }

    expect(rows.pluck("section").uniq - described_class::SECTIONS).to(be_empty)
    expect(texts.tally.select { |_, times| times > 1 }).to(be_empty)
    expect(fresh.reject { |row| Locales::STORED.all? { |key| row[key].present? } }).to(be_empty)
    expect(rows.select { |row| row["standard"] == row["text"] }).to(be_empty)
  end
end
