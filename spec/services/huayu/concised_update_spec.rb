# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::ConcisedUpdate do
  let!(:source) do
    ContentSource.find_by(slug: "moe_concised") ||
      ContentSource.create!(
        slug: "moe_concised",
        license_commercial: true,
        name: "MOE",
        enabled: true,
        enabled_for_admins: true,
        attribution: "MOE."
      )
  end

  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:lexeme) {
    create(:lexeme, text: "早點", readings: {"pinyin" => "zǎo diǎn", "zhuyin" => "ㄗㄠˇ ㄉㄧㄢˇ"})
  }
  let(:chip) { create(:lexeme, text: "吃早點") }

  before do
    dir.join("updates.json").write(
      {
        "edition" => "20260929",
        "entries" => [
          {
            "word" => "早點",
            "zhuyin" => "ㄗㄠˇ　ㄉㄧㄢˇ",
            "pinyin" => "zǎo diǎn",
            "senses" => [
              {"definition" => "早晨食用的餐點。", "collocations" => ["吃早點"]},
              {"definition" => "提早。"}
            ]
          }
        ]
      }.to_json
    )
    sense = lexeme.senses.create!(
      position: 0,
      gloss_zh: "早晨食用的餐點。",
      meanings: {"en" => "breakfast"},
      content_source: source
    )
    sense.examples.create!(text: "吃早點", kind: :collocation, position: 0, content_source: source, lexeme: chip)
  end

  after { dir.rmtree }

  def update = described_class.new(path: dir.join("updates.json"), sentences: dir.join("sentences"), io: StringIO.new)

  it "adds the new sense and keeps the translation and links of the one that stayed" do
    update.call

    senses = lexeme.senses.ordered
    expect(senses.map(&:gloss_zh)).to(eq(["早晨食用的餐點。", "提早。"]))
    expect(senses.first.meanings).to(eq("en" => "breakfast"))
    expect(senses.first.examples.first.lexeme).to(eq(chip))
  end

  it "runs once per edition" do
    expect(update).to(be_drift)

    update.call

    expect(update).not_to(be_drift)
  end
end
