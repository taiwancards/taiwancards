# frozen_string_literal: true

require "rails_helper"

RSpec.describe Collections::StudySettings do
  it "drills only the deck's cards, both ways, with examples, when nothing was ever chosen" do
    settings = described_class.new({})

    expect(settings.scope).to(eq("cards"))
    expect(settings.facets).to(be_empty)
    expect(settings.effective_facets).to(eq(%w[recognition production]))
    expect(settings).to(be_examples)
  end

  it "keeps an explicit skill choice" do
    settings = described_class.new({"facets" => %w[writing recognition tone]})

    expect(settings.effective_facets).to(eq(%w[recognition tone writing]))
  end

  it "has no recall for characters" do
    settings = described_class.new({"scope" => "characters"})

    expect(settings.effective_facets).to(eq(%w[recognition]))
  end

  it "ignores an unknown scope and a bogus skill" do
    settings = described_class.new({"scope" => "everything", "facets" => %w[nonsense reading]})

    expect(settings.scope).to(eq("cards"))
    expect(settings.facets).to(eq(%w[reading]))
  end

  describe ".build" do
    it "drops a skill the scope cannot drill" do
      built = described_class.build(facets: %w[production tone], scope: "characters", examples: "1")

      expect(built.facets).to(eq(%w[tone]))
      expect(built).not_to(be_fell_back)
    end

    it "falls back to recognition when nothing chosen applies, and says so" do
      built = described_class.build(facets: %w[production], scope: "characters", examples: "1")

      expect(built.facets).to(eq(%w[recognition]))
      expect(built).to(be_fell_back)
    end

    it "leaves an empty choice to the default without calling it a fallback" do
      built = described_class.build(facets: [], scope: "characters", examples: nil)

      expect(built.facets).to(be_empty)
      expect(built).not_to(be_fell_back)
      expect(built.effective_facets).to(eq(%w[recognition]))
    end

    it "stores only what differs from the defaults" do
      expect(described_class.build.to_h).to(eq({}))
      expect(described_class.build(facets: %w[reading], scope: "cards_and_characters", examples: "0").to_h)
        .to(eq({"facets" => %w[reading], "scope" => "cards_and_characters", "examples" => false}))
    end

    it "replaces the stored study keys and keeps the rest" do
      built = described_class.build(facets: %w[recognition], scope: "cards", examples: "1")

      expect(built.merged_into({"facets" => %w[tone], "scope" => "characters", "examples" => false, "other" => 1}))
        .to(eq({"facets" => %w[recognition], "other" => 1}))
    end
  end
end
