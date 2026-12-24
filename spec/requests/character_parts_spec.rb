# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Character parts" do
  def seed!(text, reading, gloss, level: 1, radical: nil, etymology: {})
    create(
      :lexeme,
      kind: :character,
      text:,
      readings: {"pinyin" => reading, "zhuyin" => Huayu::Zhuyin.from_pinyin(reading)},
      meanings: {"en" => gloss},
      data: {"tbcl_grade" => level, "radical" => radical, "radical_canonical" => radical, "etymology" => etymology}
    )
  end

  def curate!(**data)
    Huayu::CharacterParts.instance_variable_set(:@built, nil)
    allow(Huayu::CharacterParts::DATA).to(
      receive(:value).and_return(
        {
          "radical" => {},
          "build" => {},
          "families" => [],
          "too_close" => [],
          "other_reading_senses" => {},
          "look_alike" => []
        }.merge(
          data.transform_keys(&:to_s)
        )
      )
    )
  end

  def trainer(mode) = Nokogiri::HTML(response.body).at("[data-controller='part-#{mode}']")

  def items(mode) = JSON.parse(trainer(mode)["data-part-#{mode}-items-value"])

  def ask_for_radical!
    curate!(
      radical: {
        "請" => {
          "part" => "言",
          "place" => "left",
          "strokes" => (0..6).to_a,
          "real" => {"氵" => "清"},
          "none" => %w[土 弓]
        }
      }
    )
    seed!(
      "請",
      "qǐng",
      "please; used in 請問",
      radical: "言",
      etymology: {"type" => "pictophonetic", "semantic" => "言"}
    )
    seed!("清", "qīng", "clear", level: 5)
    get(practice_characters_path(mode: "radical", level: 1))
  end

  after { Huayu::CharacterParts.instance_variable_set(:@built, nil) }

  it "asks for the missing radical without showing the character anywhere on the page" do
    ask_for_radical!

    item = items("radical").sole
    expect(item).to(
      include("zhuyin" => "ㄑㄧㄥˇ", "pinyin" => "qǐng", "cue" => "please", "strokes" => (0..6).to_a)
    )
    expect(Nokogiri::HTML(response.body).at("main").text).not_to(include("請"))
    expect(trainer("radical").at("[role='img']")["aria-label"]).to(eq(I18n.t("character_parts.drawing")))
  end

  it "tells a wrong radical that makes another character from one that makes none" do
    ask_for_radical!

    options = items("radical").sole["options"].index_by { |option| option["part"] }
    expect(options.keys).to(match_array(%w[言 氵 土 弓]))
    expect(options.values.select { |option| option["right"] }.pluck("part")).to(eq(%w[言]))
    expect(options["氵"]["made"]).to(include("text" => "清", "pinyin" => "qīng", "meaning" => "clear"))
    expect(options["土"]["made"]).to(be_nil)
    expect(Nokogiri::HTML.fragment(options["土"]["note"]).text).to(eq(I18n.t("character_parts.none", part: "土")))
  end

  it "gives the meaning of the reading it shows and of no other" do
    curate!(build: {"地" => %w[⿰ 土 也]}, other_reading_senses: {"地" => ["to spare"]})
    readings = %w[dì de].map { |pinyin| {"pinyin" => pinyin, "zhuyin" => Huayu::Zhuyin.from_pinyin(pinyin)} }
    ground = seed!("地", "dì", "(de) adverbial particle; (dì) earth, ground; to spare")
    ground.update!(data: ground.data.merge("readings" => readings))

    get(practice_characters_path(mode: "build", level: 1))

    expect(items("build").sole).to(include("pinyin" => "dì", "cue" => "earth, ground", "meaning" => "earth, ground"))
  end

  it "names the other character that a wrong pair of parts builds" do
    curate!(
      build: {"請" => %w[⿰ 言 青], "清" => %w[⿰ 氵 青], "他" => %w[⿰ 亻 也], "她" => %w[⿰ 女 也]},
      too_close: %w[他她]
    )
    seed!("請", "qǐng", "please")
    seed!("清", "qīng", "clear")
    seed!("他", "tā", "he")
    seed!("她", "tā", "she")

    get(practice_characters_path(mode: "build", level: 1))

    asked = items("build").index_by { |item| item["text"] }
    expect(asked["請"]["tiles"]).to(include("言", "青", "氵"))
    expect(asked["請"]["made"]["氵青"]).to(include("text" => "清"))
    expect(asked["他"]["tiles"]).not_to(include("女"))
  end

  it "opens a family of one part only where three of its characters are within the level" do
    curate!(
      families: [
        {
          "part" => "青",
          "place" => "left",
          "members" => {"言" => "請", "氵" => "清", "日" => "晴"},
          "none" => %w[土 弓]
        }
      ]
    )
    seed!("請", "qǐng", "please", level: 1)
    seed!("清", "qīng", "clear", level: 2)
    seed!("晴", "qíng", "sunny", level: 3)

    get(practice_characters_path(mode: "family"))

    expect(response.body).not_to(include("level=2"))
    item = items("family").sole
    expect(item["total"]).to(eq(3))
    expect(item["tiles"].filter_map { |tile| tile.dig("made", "text") }).to(match_array(%w[請 清 晴]))
  end

  it "adds up right and asked counts per exercise and level" do
    post(practice_characters_path, params: {mode: "build", level: 2, right: 7, total: 10})
    post(practice_characters_path, params: {mode: "build", level: 2, right: 9, total: 4})

    expect(response).to(have_http_status(:no_content))
    expect(@authenticated_user.reload.character_parts_results).to(eq("build" => {"2" => [11, 14]}))
    expect(@authenticated_user.practice_runs["character_parts"]).to(eq(2))
  end

  it "refuses an unknown exercise, an unknown level and an impossible count" do
    [
      {mode: "other", level: 1, right: 1, total: 1},
      {mode: "build", level: 9, right: 1, total: 1},
      {mode: "family", level: 3, right: 1, total: 6}
    ].each do |params|
      post(practice_characters_path, params:)
      expect(response).to(have_http_status(:unprocessable_content))
    end
  end

  it "lets a guest play and keeps nothing", :no_auth do
    get(practice_characters_path)
    expect(response).to(have_http_status(:ok))

    written = count_queries {
      post(practice_characters_path, params: {mode: "build", level: 1, right: 1, total: 2})
    }
      .statements
      .grep(/\A\s*(INSERT|UPDATE|DELETE)\b/i)
    expect(response).to(have_http_status(:no_content))
    expect(written).to(be_empty)
  end

  it "holds data in which every option is what it claims to be" do
    data = Huayu::CharacterParts::DATA.value

    data["radical"].each do |text, entry|
      expect(entry["real"].size + entry["none"].size).to(be >= Huayu::CharacterParts::OPTIONS - 1, text)
      expect(entry["real"].keys & entry["none"]).to(be_empty, text)
      expect(entry["real"].keys + entry["none"]).not_to(include(entry["part"]), text)
      expect(entry["real"].values).not_to(include(text))
    end

    expect(data["build"].values.uniq.size).to(eq(data["build"].size))
    data["families"].each do |row|
      expect(row["members"].size).to(be >= Huayu::CharacterParts::FAMILY_MIN, row["part"])
      expect(row["members"].keys & row["none"]).to(be_empty, row["part"])
    end
  end
end
