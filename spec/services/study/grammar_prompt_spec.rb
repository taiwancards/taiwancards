# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::GrammarPrompt do
  def lesson(head:, sentences:)
    examples = sentences.map { |zh| instance_double(Huayu::GrammarLessons::Example, zh:) }
    instance_double(Huayu::GrammarLessons::Lesson, head:, examples:)
  end

  it "takes the next example on every review and starts over after the last one" do
    point = lesson(head: "會", sentences: %w[我會游泳。 她會開車。 你會不會？])

    shown = (0..3).map { |turn| described_class.new(point, turn:).sentence }

    expect(shown).to(eq(%w[我會游泳。 她會開車。 你會不會？ 我會游泳。]))
  end

  it "blanks a head that stands in the sentence exactly once" do
    prompt = described_class.new(
      lesson(head: "因為", sentences: %w[因為下雨，我沒去。]),
      blanks: %w[因為下雨，我沒去。]
    )

    expect(prompt).to(be_blanked)
    expect(prompt.before).to(eq(""))
    expect(prompt.after).to(eq("下雨，我沒去。"))
    expect(prompt.question).to(eq("＿＿下雨，我沒去。"))
  end

  it "leaves a sentence whole when the head repeats or the sentence is not listed" do
    repeated = described_class.new(lesson(head: "會", sentences: %w[你會不會？]), blanks: %w[你會不會？])
    unlisted = described_class.new(
      lesson(head: "比", sentences: %w[河水比較乾淨。]),
      blanks: %w[我比你高。]
    )

    expect(repeated).not_to(be_blanked)
    expect(unlisted).not_to(be_blanked)
  end

  it "answers without a lesson, an example or a head" do
    expect(described_class.new(nil)).not_to(be_blanked)
    expect(described_class.new(nil).example).to(be_nil)
    expect(described_class.new(lesson(head: "會", sentences: []), turn: 2)).not_to(be_blanked)
    expect(described_class.new(lesson(head: nil, sentences: %w[我會游泳。]))).not_to(be_blanked)
  end
end
