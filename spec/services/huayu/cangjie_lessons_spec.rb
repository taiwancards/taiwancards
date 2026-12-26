# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CangjieLessons do
  KINDS = %w[prose note keyboard shapes try choose line devices details].freeze
  TASKS = %w[type key choose line].freeze

  def blocks_of(rows) = rows.flat_map { |block| [block, *blocks_of(block["blocks"].to_a)] }

  let(:chars) { described_class.chars }

  it "gives every key of the course one lesson" do
    keys = described_class.all.filter_map(&:key)

    expect(keys).to(eq(keys.uniq))
    expect(Huayu::Cangjie::KEYS.keys - ["z"]).to(match_array(keys))
  end

  it "uses only blocks and tasks the pages can draw" do
    blocks = described_class.all.flat_map { |lesson| blocks_of(lesson.blocks) }

    expect(blocks.pluck("kind") - KINDS).to(be_empty)
    expect(described_class.all.flat_map(&:quiz).pluck("kind") - TASKS).to(be_empty)
  end

  it "stays inside five keys and lists the taught code first" do
    codes = chars.values.flat_map { |row| row["codes"] }

    expect(codes.map(&:length).max).to(be <= 5)
    expect(chars.reject { |char, row| row["codes"].first == described_class.code_of(char) }).to(be_empty)
  end

  it "gives every explained character one part per key and every stroke one place" do
    broken = chars.select do |_, row|
      next false if row["parts"].blank?

      strokes = row["parts"].reject { |part| part["shared"] }.flat_map { |part| part["strokes"] } +
        row["dropped"].to_a
      row["parts"].pluck("key").join != row["codes"].first || strokes.sort != (1..row["strokes"].size).to_a
    end

    expect(broken.keys).to(be_empty)
  end

  it "lists a character among the ones that share its code" do
    strays = chars.filter_map { |char, row| char if row["mates"].exclude?(char) }

    expect(strays).to(be_empty)
  end

  it "has a reachable answer in every choice" do
    tasks = described_class.all.flat_map { |lesson| blocks_of(lesson.blocks) + lesson.quiz }
    choices = tasks.select { |task| task["options"] }

    expect(choices).to(all(satisfy { |task| task["options"][task["answer"]].present? }))
  end

  it "knows which characters a lesson needs" do
    lesson = described_class.find("n")
    needed = described_class.characters_in(lesson)

    expect(needed).to(eq(needed.uniq))
    expect(needed).to(include(*lesson.quiz.select { |task| task["kind"] == "type" }.pluck("char")))
  end

  it "gives the ladder every top character" do
    expect(described_class.characters_in(described_class.find("novice"))).to(include(*described_class.top))
  end

  it "says from which lesson a code can be typed" do
    first = described_class.all.first

    expect(described_class.lesson_for_code(first.taught[0])).to(eq(first))
    expect(first.teaches?("")).to(be(false))
    expect(described_class.lesson_for_code("z")).to(be_nil)
  end

  it "finds a lesson by slug and walks to its neighbors" do
    lesson = described_class.all.second
    previous, following = described_class.neighbors(lesson)

    expect(described_class.find(lesson.slug)).to(eq(lesson))
    expect([previous, following]).to(eq([described_class.all.first, described_class.all.third]))
    expect(described_class.find("nope")).to(be_nil)
  end

  it "keeps a code for every character of the speed rounds" do
    pool = described_class.core + described_class.exam

    expect(pool).to(all(satisfy { |row| row["char"].present? && row["codes"].present? }))
  end
end
