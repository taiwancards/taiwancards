# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::HomonymRepair do
  let(:root) { Rails.root.join("tmp/homonym_repair_spec_#{SecureRandom.hex(4)}") }
  let(:store) { root.join("sense_glosses.jsonl") }
  let(:page_meanings) do
    {
      "en" => "Xingfu (MRT station)",
      "ru" => "станция метро Xingfu",
      "vi" => "ga Hạnh Phúc",
      "de" => "Xingfu (MRT-Station)"
    }
  end

  before do
    root.join("huayu").mkpath
    root.join("dictionaries").mkpath
    store.write("")
    stub_const("#{Huayu::SenseGlossStore}::PATH", store)
  end

  after { root.rmtree if root.exist? }

  def file(relative, content) = root.join(relative).write(JSON.generate(content))

  def repair(textbook: {}) = described_class.new(io: StringIO.new, root:, textbook:)

  def damaged(
    text: "幸福",
    meanings: page_meanings,
    data: {},
    readings: {"pinyin" => "Xìngfú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"}
  )
    create(
      :lexeme,
      kind: :word,
      text:,
      meanings:,
      readings:,
      sources: ["TBCL 4", "Taiwan everyday"],
      data: {
        "lines" => {"環狀線" => 12},
        "page" => {
          "source" => "Taiwan everyday",
          "meanings" => page_meanings,
          "readings" => {"pinyin" => "Xìngfú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"},
          "taiwan_only" => true,
          "register" => "neutral",
          "origin" => "taiwanese-mandarin",
          "tier" => 3,
          "note" => {"en" => "A stop."}
        }
      }.merge(data)
    )
  end

  it "restores each headline from the first source that has it and removes what nothing can restore" do
    file("huayu/gloss_overrides.json", {"幸福" => {"en" => "happiness; happy", "replace" => true}})
    file("huayu/ru_glosses.json", {"幸福" => "счастье"})
    file("huayu/vi_glosses.json", {"lexemes" => {"幸福" => "hạnh phúc"}})
    lexeme = damaged(meanings: page_meanings.merge("ja" => "幸せ"))

    result = repair.call

    expect(lexeme.reload.meanings).to(
      eq("en" => "happiness; happy", "ru" => "счастье", "vi" => "hạnh phúc", "ja" => "幸せ")
    )
    expect(result.restored).to(eq(3))
    expect(result.removed).to(eq(1))
    expect(lexeme.search_text).not_to(include("hạnh phúc ga"))
  end

  it "takes the textbook gloss before the gloss files, and never a raw CEDICT gloss" do
    file(
      "dictionaries/cedict.json",
      {"幸福" => {"pinyin" => "xìng fú", "glosses" => ["see 幸福市[Xing4 fu2 Shi4]", "happiness"]}}
    )
    lexeme = damaged

    repair(textbook: {"幸福" => {"ru" => "счастье (учебник)"}}).call

    expect(lexeme.reload.meanings).to(eq("ru" => "счастье (учебник)"))
    expect(repair.gaps["en"]).to(eq(["幸福"]))
  end

  it "keeps the page gloss off a homonym even when a gloss file carries it, so the enrichers cannot bring it back" do
    file("huayu/ind_glosses.json", {"lexemes" => {"中原" => "Zhongyuan"}, "senses" => {}})
    file("huayu/de_glosses.json", {"lexemes" => {}, "senses" => {"中原" => {"平原。" => "Zhongyuan-Station"}}})
    file("huayu/ru_glosses.json", {"中原" => "станция Zhongyuan"})
    lexeme = damaged(
      text: "中原",
      meanings: {"ind" => "Zhongyuan", "de" => "Zhongyuan-Station", "ru" => "станция Zhongyuan"}
    )
    lexeme.data["page"]["meanings"] = {
      "ind" => "Zhongyuan",
      "de" => "Zhongyuan-Station",
      "ru" => "станция Zhongyuan"
    }
    lexeme.save!
    sense = lexeme
      .senses
      .create!(position: 0, gloss_zh: "平原。", meanings: {"ind" => "Zhongyuan", "de" => "Zhongyuan-Station"})

    repair.call
    Huayu::RuEnricher.new(path: root.join("huayu/ru_glosses.json"), curated: Huayu::CuratedGlosses.new(paths: [])).call
    %w[ind de].each do |key|
      Huayu::LocaleGlossEnricher
        .new(
          locale: key,
          path: root.join("huayu/#{key}_glosses.json"),
          curated: Huayu::CuratedGlosses.new(paths: [])
        )
        .call
    end

    Huayu::SenseMeaningFiller.new(io: StringIO.new).call

    expect(lexeme.reload.meanings).to(eq({}))
    expect(sense.reload.meanings).to(eq({}))
    expect(repair.drift?).to(be(false))
  end

  it "keeps a sense translation of a word with several senses that happens to equal the page gloss" do
    store.write(JSON.generate({word: "出口", zh: "出去的門。", en: "exit", ru: "выход"}))
    lexeme = damaged(text: "出口", meanings: {"en" => "to export"})
    lexeme.data["page"]["meanings"] = {"en" => "exit", "ru" => "выход"}
    lexeme.save!
    exit = lexeme
      .senses
      .create!(position: 0, gloss_zh: "出去的門。", meanings: {"en" => "exit", "ru" => "выход"})
    lexeme.senses.create!(position: 1, gloss_zh: "輸出貨物。", meanings: {"en" => "to export"})

    expect(repair.drift?).to(be(false))
    repair.call
    expect(exit.reload.meanings).to(eq("en" => "exit", "ru" => "выход"))
  end

  it "leaves no page gloss in a one-sense homonym once the sense filler has run" do
    lexeme = damaged(
      text: "安康",
      meanings: {"en" => "Xingfu (MRT station)", "ru" => "станция метро Xingfu"},
      data: {"readings" => [{"pinyin" => "ān kāng", "zhuyin" => "ㄢ ㄎㄤ"}]}
    )
    sense = lexeme.senses.create!(position: 0, gloss_zh: "安好健康。", meanings: page_meanings)
    file("huayu/ru_glosses.json", {"安康" => "благополучие"})

    repair.call
    Huayu::SenseMeaningFiller.new(io: StringIO.new).call

    page_values = page_meanings.to_a
    expect(sense.reload.meanings.to_a & page_values).to(be_empty)
    expect(lexeme.reload.meanings.to_a & page_values).to(be_empty)
    expect(sense.meanings).to(eq("ru" => "благополучие"))
    expect(repair.drift?).to(be(false))
  end

  it "falls back to the first sense, but never to one that carries the page gloss itself" do
    lexeme = damaged
    lexeme
      .senses
      .create!(
        position: 0,
        gloss_zh: "指生活圓滿愉快。",
        meanings: {"en" => "happiness, blessing", "ru" => "станция метро Xingfu"}
      )

    repair.call

    expect(lexeme.reload.meanings).to(eq("en" => "happiness, blessing"))
  end

  it "restores the readings from the word's own reading list" do
    lexeme = damaged(data: {"readings" => [{"pinyin" => "xìng fú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"}]})

    expect(repair.call.readings).to(eq(1))
    expect(lexeme.reload.readings).to(eq("pinyin" => "xìng fú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"))
  end

  it "restores the readings from the graded list when the word has no reading list" do
    file("huayu/school_levels.json", [{"traditional" => "幸福", "level" => "進階-第4級", "pinyin" => "xìngfú"}])
    lexeme = damaged

    repair.call

    expect(lexeme.reload.readings).to(eq("pinyin" => "xìngfú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"))
  end

  it "leaves the reading of a single character alone when the character itself is read that way" do
    reading = {"pinyin" => "hāng", "zhuyin" => "ㄏㄤ"}
    create(:lexeme, kind: :character, text: "夯", readings: reading)
    word = damaged(text: "夯", readings: reading)
    word.update!(data: word.data.merge("page" => word.data["page"].merge("readings" => reading)))
    file("dictionaries/cedict.json", "夯" => {"pinyin" => "bèn"})

    repair.call

    expect(word.reload.readings["pinyin"]).to(eq("hāng"))
  end

  it "leaves a reading alone that only differs from the page's by spacing" do
    lexeme = damaged(
      text: "塑膠",
      readings: {"pinyin" => "sùjiāo"},
      data: {"readings" => [{"pinyin" => "sù jiāo"}]}
    )
    lexeme.data["page"]["readings"] = {"pinyin" => "sùjiāo"}
    lexeme.save!

    repair.call

    expect(lexeme.reload.readings).to(eq("pinyin" => "sùjiāo"))
  end

  it "drops the descriptive values the page wrote onto the word, and only those" do
    lexeme = damaged(
      data: {
        "taiwan_only" => true,
        "register" => "neutral",
        "origin" => "moe_concised",
        "tier" => 3,
        "note" => {"en" => "A stop."}
      }
    )

    expect(repair.call.keys).to(eq(4))
    expect(lexeme.reload.data.keys).not_to(include("taiwan_only", "register", "tier", "note"))
    expect(lexeme.data).to(include("origin" => "moe_concised", "lines" => {"環狀線" => 12}))
  end

  it "restores or clears, in every locale, a sense that carries the page gloss" do
    store.write(JSON.generate({word: "幸福", zh: "指生活圓滿愉快。", en: "happiness", ru: nil}))
    file("huayu/de_glosses.json", {"lexemes" => {}, "senses" => {"幸福" => {"指生活圓滿愉快。" => "Glück"}}})
    lexeme = damaged
    sense = lexeme
      .senses
      .create!(position: 0, gloss_zh: "指生活圓滿愉快。", meanings: page_meanings.merge("ja" => "幸せ"))

    result = repair.call

    expect(sense.reload.meanings).to(eq("en" => "happiness", "de" => "Glück", "ja" => "幸せ"))
    expect(result.senses_restored).to(eq(2))
    expect(result.senses_cleared).to(eq(2))
    expect(lexeme.reload.meanings["en"]).to(eq("happiness"))
  end

  it "reports drift only while something is left to repair, and is idempotent" do
    file("huayu/ru_glosses.json", {"幸福" => "счастье"})
    lexeme = damaged(
      data: {"readings" => [{"pinyin" => "xìng fú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"}], "taiwan_only" => true}
    )

    expect(repair.drift?).to(be(true))
    repair.call
    after_first = lexeme.reload.attributes.except("updated_at")

    expect(repair.drift?).to(be(false))
    second = repair.call
    expect(lexeme.reload.attributes.except("updated_at")).to(eq(after_first))
    expect(second.lexemes).to(eq(0))
  end

  it "leaves words without a page side alone" do
    lexeme = create(
      :lexeme,
      kind: :word,
      text: "捷運",
      meanings: {"en" => "metro, MRT"},
      sources: ["Taiwan everyday"]
    )

    expect(repair.drift?).to(be(false))
    repair.call
    expect(lexeme.reload.meanings).to(eq("en" => "metro, MRT"))
  end

  it "lists per locale the homonyms left without a headline" do
    damaged(meanings: {"en" => "happiness"})

    gaps = repair.gaps

    expect(gaps["en"]).to(be_empty)
    expect(gaps["ru"]).to(eq(["幸福"]))
  end
end
