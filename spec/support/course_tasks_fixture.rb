# frozen_string_literal: true

module CourseTasksFixture
  def self.said(zh, en, **rest) = CourseFixture.said(zh, en, en, **rest)

  CHECKS = [said("安安想喝咖啡。", "An-an wants coffee.", answer: false)].freeze

  RETELLING = {
    "lines" => [said("安安請我[喝]一杯[茶]。", "An-an offers me a cup of tea.")],
    "bank" => %w[茶 喝 水]
  }.freeze

  DRILLS = [
    said("你是老師[嗎]？", "Are you a teacher?", kind: "cloze", wrong: %w[呢 吧 很]),
    said(
      nil,
      "Do you want tea?",
      kind: "order",
      chunks: %w[你 要 喝茶 嗎],
      accept: [],
      extras: %w[呢],
      tail: "？"
    )
      .except("zh")
  ].freeze

  def self.lesson(base)
    base.merge(
      "checks" => CHECKS,
      "retelling" => RETELLING,
      "grammar" => base["grammar"].map { |ref| ref.merge("drills" => DRILLS) }
    )
  end

  DATA = CourseFixture::DATA
    .merge(
      "lessons" => [lesson(CourseFixture::DATA["lessons"].first), *CourseFixture::DATA["lessons"].drop(1)]
    )
    .freeze
end
