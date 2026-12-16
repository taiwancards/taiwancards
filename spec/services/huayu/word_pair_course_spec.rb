# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::WordPairCourse do
  let(:pair) { Huayu::WordPairs.find("hui-neng-keyi") }

  it "names the lesson that first teaches each word of a set" do
    entries = described_class.entries_for(pair)

    expect(entries.map(&:word)).to(eq(pair.texts))
    entries.each { |entry| expect(entry.lesson.vocabulary.map(&:zh)).to(include(entry.word)) }
  end

  it "shows a set in the lesson where its second word arrives" do
    order = Huayu::CourseLessons.lessons.each_with_index.to_h { |lesson, at| [lesson.slug, at] }
    second = described_class.entries_for(pair).map(&:lesson).sort_by { |lesson| order.fetch(lesson.slug) }.second

    expect(described_class.for_lesson(second)).to(include(pair))
  end

  it "shows a set in one lesson at most" do
    shown = Huayu::CourseLessons.lessons.flat_map { |lesson| described_class.for_lesson(lesson) }

    expect(shown.uniq.size).to(eq(shown.size))
    expect(shown.size).to(be > 100)
  end
end
