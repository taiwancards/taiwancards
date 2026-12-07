# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseExplainer do
  let(:languages) { {en: nil, ru: nil, vi: nil, de: nil, ind: nil, ja: nil} }

  let(:words) do
    [
      Huayu::CourseLessons::Word.new(
        **languages,
        zh: "晚上",
        zhuyin: "ㄨㄢˇ ˙ㄕㄤ",
        pinyin: "wǎnshang",
        pos: "n.",
        en: "evening",
        ru: "вечер",
        register: "standard",
        tier: "list",
        form_of: nil
      )
    ]
  end

  let(:usage) do
    [
      Huayu::CourseLessons::Usage.new(
        **languages,
        zh: "禮拜六",
        street: "禮拜六",
        standard: "星期六",
        en: "Say 禮拜 in speech.",
        ru: "В речи — 禮拜."
      ),
      Huayu::CourseLessons::Usage.new(
        **languages,
        zh: "不會",
        street: nil,
        standard: nil,
        en: "The answer to thanks."
      )
    ]
  end

  let(:lines) do
    [
      Huayu::CourseLessons::Line.new(
        **languages,
        who: "安安",
        zh: "你禮拜六有空嗎？",
        en: "Free on Saturday?",
        grammar: ["ma"]
      )
    ]
  end

  let(:lesson) do
    Huayu::CourseLessons::Lesson.new(
      slug: "time",
      number: 6,
      stage: "novice1",
      zh_title: "",
      title: {},
      situation: {},
      say: nil,
      blocks: [
        Huayu::CourseLessons::Block.new(
          kind: "dialogue",
          register: "spoken",
          style: nil,
          details: {},
          parts: lines,
          glosses: []
        )
      ],
      vocabulary: words,
      grammar: [Huayu::CourseLessons::GrammarRef.new(slug: "ma")],
      culture_note: nil,
      links: [],
      recycle: [],
      usage:,
      exercises: []
    )
  end

  let(:explainer) { described_class.new([lesson]) }

  def task(kind, **fields)
    Huayu::CourseLessons::Exercise.new(
      kind:,
      zh: fields[:zh],
      gloss: {},
      options: fields.fetch(:options, []),
      answer: fields.fetch(:answer, 0),
      chunks: fields.fetch(:chunks, []),
      order: [],
      pairs: [],
      grammar: fields[:grammar]
    )
  end

  it "gives a word task the word with its reading and gloss" do
    note = explainer.call(task("reading", options: %w[早上 晚上], answer: 1), :ru)

    expect([note.kind, note.zh, note.reading, note.body]).to(
      eq([:word, "晚上", "ㄨㄢˇ ˙ㄕㄤ · wǎnshang", "вечер"])
    )
  end

  it "links a sentence task to the grammar lesson its line carries" do
    note = explainer.call(task("order", chunks: %w[你 禮拜 六 有空 嗎]), :en)

    expect([note.kind, note.grammar.slug]).to(eq([:grammar, "ma"]))
  end

  it "links an authored cloze to the grammar lesson it names" do
    note = explainer.call(task("cloze", zh: "我＿＿學生。", options: %w[是 很], grammar: "shi"), :en)

    expect([note.kind, note.grammar.slug]).to(eq([:grammar, "shi"]))
  end

  it "explains a street task with its usage note" do
    note = explainer.call(task("street", zh: "星期六", options: %w[晚上 禮拜六], answer: 1), :en)

    expect([note.kind, note.zh, note.body]).to(eq([:usage, "星期六 → 禮拜六", "Say 禮拜 in speech."]))
  end

  it "explains a situation task with the note about the phrase its answer uses" do
    note = explainer.call(task("situation", options: ["謝謝！", "不會啦！"], answer: 1), :en)

    expect([note.kind, note.zh, note.body]).to(eq([:usage, "不會", "The answer to thanks."]))
  end

  it "stays silent when there is nothing true to say" do
    expect(explainer.call(task("pair"), :en)).to(be_nil)
    expect(explainer.call(task("order", chunks: %w[我 很 好]), :en)).to(be_nil)
    expect(explainer.call(task("situation", options: %w[好 對]), :en)).to(be_nil)
  end
end
