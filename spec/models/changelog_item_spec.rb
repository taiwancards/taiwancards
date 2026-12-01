# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChangelogItem do
  def parts(line) = described_class.new(line).parts.map { |part| [part.text, part.path] }

  it "splits a line into text and site links" do
    expect(parts("[Course](/course): lessons")).to(eq([["Course", "/course"], [": lessons", nil]]))
    expect(parts("see [A](/a) and [B](/b/c?x=1)")).to(
      eq([["see ", nil], ["A", "/a"], [" and ", nil], ["B", "/b/c?x=1"]])
    )
  end

  it "keeps a line without links whole" do
    expect(parts("Plain line")).to(eq([["Plain line", nil]]))
    expect(parts("")).to(eq([]))
    expect(parts(nil)).to(eq([]))
  end

  it "leaves anything that is not a site path as the literal text" do
    [
      "[Site](https://example.com)",
      "[Host](//example.com)",
      "[Slash](/\\example.com)",
      "[Root](/)",
      "[Script](javascript:alert(1))",
      "[Relative](course)",
      "[Spaced](/a b)",
      "[ ](/course)",
      "[](/course)"
    ].each do |line|
      expect(parts(line)).to(eq([[line, nil]]), line)
    end
  end

  it "reads the link's text without brackets and path" do
    expect(described_class.new("[Course](/course): lessons and [x](https://e.com)").plain).to(
      eq("Course: lessons and [x](https://e.com)")
    )
  end

  it "puts the interface language in front of the path unless one is there" do
    link = described_class.new("[a](/course/1?x=1#top)").parts.first

    expect(link.href("ru")).to(eq("/ru/course/1?x=1#top"))
    expect(described_class.new("[a](/ja/course)").parts.first.href("ru")).to(eq("/ja/course"))
    expect(described_class.new("[a](/rubric)").parts.first.href("ru")).to(eq("/ru/rubric"))
  end
end
