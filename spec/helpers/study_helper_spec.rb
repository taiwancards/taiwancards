# frozen_string_literal: true

require "rails_helper"

RSpec.describe StudyHelper do
  describe "#leading_senses" do
    def senses(meaning, limit)
      helper.leading_senses(
        Lexeme.new(text: "口", kind: :radical, meanings: {"en" => meaning}),
        limit
      )
    end

    around { |example| I18n.with_locale(:en, &example) }

    it "drops whole senses that do not fit" do
      expect(senses("mouth; opening; measure word for family members", 20)).to(eq("mouth; opening"))
    end

    it "keeps the order and stops at the first sense that is too long" do
      expect(senses("mouth; measure word for family members; gate", 20)).to(eq("mouth"))
    end

    it "never cuts the first sense" do
      expect(senses("measure word for family members", 10)).to(eq("measure word for family members"))
    end

    it "accepts a missing meaning" do
      expect(senses(nil, 10)).to(eq(""))
    end
  end
end
