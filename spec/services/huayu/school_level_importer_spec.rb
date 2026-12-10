# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::SchoolLevelImporter do
  let(:scratch) { Pathname(Dir.mktmpdir) }
  let(:path) { scratch.join("school_levels.json") }

  after { scratch.rmtree }

  def import(*rows)
    path.write(JSON.generate(rows))
    described_class.new(path:).call
  end

  it "imports the Taiwan form with its school grade" do
    import({"traditional" => "相片", "pinyin" => "xiàngpiàn", "level" => "基礎-第2級"})
    expect(Lexeme.find_by(text: "相片").data["tbcl_grade"]).to(eq(2))
  end

  it "never creates China vocabulary the official list still carries" do
    import(
      {"traditional" => "那兒", "pinyin" => "nàr", "level" => "基礎-第1級"},
      {"traditional" => "信息", "pinyin" => "xìnxī", "level" => "精熟-第7級"}
    )
    expect(Lexeme.where(text: %w[那兒 信息])).to(be_empty)
  end
end
