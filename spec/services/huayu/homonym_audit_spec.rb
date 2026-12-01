# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::HomonymAudit do
  let(:page) { Rails.root.join("tmp/homonym_audit_spec_#{SecureRandom.hex(4)}.json") }

  after { page.delete if page.exist? }

  def audit(entries)
    page.write(entries.to_json)
    described_class.new(paths: [page.to_s]).call
  end

  def word(text, sense_en: nil, sources: ["TBCL 3"])
    lexeme = create(:lexeme, kind: :word, text:, sources:)
    lexeme.senses.create!(position: 0, gloss_zh: "釋義。", meanings: {"en" => sense_en}.compact) if sense_en
    lexeme
  end

  it "lists an entry without a decision whose text is a dictionary word" do
    word("幸福")
    word("安康", sense_en: "safe and sound", sources: ["Taiwan everyday"])
    create(:lexeme, kind: :word, text: "珍奶", sources: ["Taiwan everyday"])

    report = audit(
      [
        {"text" => "幸福", "en" => "Xingfu"},
        {"text" => "安康", "en" => "Ankang"},
        {"text" => "珍奶", "en" => "bubble tea"},
        {"text" => "新詞", "en" => "new"}
      ]
    )

    expect(report.undecided.map(&:text)).to(eq(%w[幸福 安康]))
    expect(report.suspicious).to(be_empty)
  end

  it "lists a same-word entry whose English gloss shares no content word with any English sense" do
    word("塑膠", sense_en: "plastic, plastics")
    word("便當", sense_en: "a boxed lunch")
    word("公寓")

    report = audit(
      [
        {"text" => "塑膠", "en" => "to be ignored", "homonym" => false},
        {"text" => "便當", "en" => "boxed lunches", "homonym" => false},
        {"text" => "公寓", "en" => "apartment", "homonym" => false},
        {"text" => "幸福", "en" => "Xingfu", "homonym" => true}
      ]
    )

    expect(report.suspicious.map(&:text)).to(eq(%w[塑膠]))
    expect(report.undecided).to(be_empty)
  end
end
