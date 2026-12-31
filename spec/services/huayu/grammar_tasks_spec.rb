# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::GrammarTasks do
  let(:data) { described_class::DATA.value }

  it "holds tasks for taught lessons only" do
    expect(data.keys - Huayu::GrammarLessons.taught.map(&:slug)).to(be_empty)
  end

  it "gives every taught lesson at least two tasks from its own examples" do
    short = Huayu::GrammarLessons.taught.reject { |lesson| lesson.tasks.size >= 2 }

    expect(short.map(&:slug)).to(be_empty)
    expect(Huayu::GrammarLessons.taught.sum { |lesson| lesson.tasks.size }).to(eq(data.values.sum(&:size)))
  end

  it "cuts one gap out of every sentence and offers four different options" do
    data.each do |slug, tasks|
      tasks.each do |task|
        expect(task["zh"].scan(task["gap"]).size).to(eq(1), "#{slug} #{task["zh"]}")
        expect([task["gap"], *task["wrong"]].compact_blank.uniq.size).to(eq(4), "#{slug} #{task["zh"]}")
      end
    end
  end

  it "is written in traditional characters" do
    data.each_value do |tasks|
      tasks.flat_map { |task| [task["zh"], task["gap"], *task["wrong"]] }.each do |line|
        expect(Huayu::SimpToTrad.convert(line).first).to(eq(line))
      end
    end
  end

  describe ".for_lesson" do
    let(:lesson) { Huayu::GrammarLessons.find("shi") }
    let(:example) { lesson.examples.first }
    let(:task) { {"zh" => "我是學生。", "gap" => "是", "wrong" => %w[在 有 很]} }

    it "blanks the gap, keeps the translations and gives the same order every time" do
      allow(described_class::DATA).to(receive(:value).and_return("shi" => [task]))

      exercise = described_class.for_lesson(lesson).sole

      expect(exercise).to(have_attributes(kind: "cloze", zh: "我＿＿學生。", right_option: "是"))
      expect(exercise.options).to(match_array(%w[是 在 有 很]))
      expect(exercise.gloss).to(include("en" => example.en, "ind" => example.ind))
      expect(described_class.for_lesson(lesson).sole).to(eq(exercise))
    end

    it "leaves out a sentence that is no longer among the examples" do
      allow(described_class::DATA).to(receive(:value).and_return("shi" => [task.merge("zh" => "他是醫生。")]))

      expect(described_class.for_lesson(lesson)).to(be_empty)
    end
  end
end
