# frozen_string_literal: true

require "rails_helper"

RSpec.describe CourseHelper do
  def point(head:, pattern:) = Data.define(:head, :pattern).new(head:, pattern:)

  let(:points) do
    {
      "lai-come" => point(head: "來", pattern: "來"),
      "de-mark" => point(head: "得", pattern: "V得Adv2"),
      "de-able" => point(head: "得", pattern: "V得C"),
      "gei-for" => point(head: "給", pattern: "給1"),
      "gei-give" => point(head: "給", pattern: "給2"),
      "gei-let" => point(head: "給", pattern: "給（N）V")
    }
  end

  def lesson(*slugs)
    refs = slugs.map { |slug| Huayu::CourseLessons::GrammarRef.new(slug:) }
    instance_double(Huayu::CourseLessons::Lesson, taught_grammar: refs)
  end

  before { allow(Huayu::GrammarLessons).to(receive(:find)) { |slug| points[slug] } }

  it "labels a chip with its head while the head is unique in the lesson" do
    expect(helper.course_grammar_chips(lesson("lai-come", "de-mark")).map(&:first)).to(eq(%w[來 得]))
  end

  it "labels repeated heads with their pattern, the trailing sense number removed" do
    expect(helper.course_grammar_chips(lesson("lai-come", "de-mark", "de-able")).map(&:first)).to(
      eq(%w[來 V得Adv V得C])
    )
  end

  it "keeps the sense number only where the patterns would still read the same" do
    expect(helper.course_grammar_chips(lesson("gei-for", "gei-give", "gei-let")).map(&:first)).to(
      eq(%w[給1 給2 給（N）V])
    )
  end
end
