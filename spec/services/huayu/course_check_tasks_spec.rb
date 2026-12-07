# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseCheck do
  def problems(lesson) = described_class.new(CourseFixture::DATA.merge("lessons" => [lesson])).call

  def said(zh, **rest) = CourseFixture.said(zh, "Gloss", "Глосса", **rest)

  let(:lesson) do
    CourseFixture::BLOCK_LESSON.deep_dup.merge(
      "recycle" => [],
      "checks" => CourseTasksFixture::CHECKS.deep_dup,
      "retelling" => CourseTasksFixture::RETELLING.deep_dup,
      "grammar" => [{"slug" => "ma", "drills" => CourseTasksFixture::DRILLS.deep_dup}]
    )
  end

  def ours(found) = found.map { |text| text.delete_prefix("notice-board: ") }

  it "finds nothing wrong in well-formed checks, retelling and drills" do
    expect(problems(lesson)).to(eq([]))
  end

  it "wants Mandarin, a boolean answer and six translations in a check" do
    lesson["checks"] = [said("", answer: "yes").except("ja")]

    expect(ours(problems(lesson))).to(
      contain_exactly("check 0: no Mandarin", "check 0: answer must be true or false", "check 0: no ja")
    )
  end

  it "wants gaps, sound brackets, a bank that covers them and translations in a retelling" do
    lesson["retelling"] = {
      "lines" => [said("沒有空格。"), said("[[喝]]茶。").except("vi"), said("我[]喝。")],
      "bank" => []
    }
    expect(ours(problems(lesson))).to(
      include(
        "retelling line 1: nested brackets",
        "retelling line 1: no vi",
        "retelling line 2: empty brackets"
      )
    )

    lesson["retelling"] = {"lines" => [said("沒有空格。")], "bank" => []}
    expect(ours(problems(lesson))).to(eq(["retelling: no gap"]))

    lesson["retelling"] = {"lines" => [said("[茶]和[茶]。")], "bank" => %w[茶 水]}
    expect(ours(problems(lesson))).to(eq(["retelling: the bank lacks 茶"]))
  end

  it "wants one gap and three distinct wrong options in a cloze drill" do
    lesson["grammar"][0]["drills"] = [
      said("你是[老師][嗎]？", kind: "cloze", wrong: %w[呢 呢 吧]),
      said("你好[嗎]？", kind: "cloze", wrong: %w[嗎 呢 吧])
    ]

    expect(ours(problems(lesson))).to(
      contain_exactly(
        "drill ma 0: needs exactly one gap",
        "drill ma 0: needs three distinct wrong options",
        "drill ma 1: a wrong option is the answer"
      )
    )
  end

  it "wants three chunks, true reorderings and extras that are no chunk in an order drill" do
    lesson["grammar"][0]["drills"] = [
      said(nil, kind: "order", chunks: %w[你 好], accept: [%w[好 你 嗎]], extras: %w[你]).except("zh")
    ]

    expect(ours(problems(lesson))).to(
      contain_exactly(
        "drill ma 0: needs at least three chunks",
        "drill ma 0: accept 0 is not a reordering of the chunks",
        "drill ma 0: extra 你 is also a chunk"
      )
    )
  end

  it "takes only the two drill kinds, on a grammar point of the lesson that exists" do
    lesson["grammar"] = [
      {"slug" => "ma", "drills" => [said("你好。", kind: "pair")]},
      {"slug" => "no-such-point", "drills" => CourseTasksFixture::DRILLS.deep_dup}
    ]
    lesson["drills"] = CourseTasksFixture::DRILLS.deep_dup

    expect(ours(problems(lesson))).to(
      contain_exactly(
        "drill ma 0: kind \"pair\" is not cloze or order",
        "drills on \"no-such-point\": no such grammar lesson",
        "drills must sit on a grammar ref of the lesson"
      )
    )
  end
end
