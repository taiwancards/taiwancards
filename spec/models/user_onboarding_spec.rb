# frozen_string_literal: true

require "rails_helper"

RSpec.describe User do
  def user_with(prefs) = build(:user, prefs:)

  describe "#language_step?" do
    it "asks a new account that has chosen nothing" do
      expect(user_with({}).language_step?).to(be(true))
    end

    it "still asks when a door or a goal is already known" do
      expect(user_with("entry_door" => "exam", "goal" => "tocfl").language_step?).to(be(true))
      expect(user_with("goal" => "classes").language_step?).to(be(true))
    end

    it "never asks again once a language is chosen" do
      expect(user_with("language_chosen" => true).language_step?).to(be(false))
    end

    it "never asks an account that finished the questionnaire before the language step existed" do
      expect(user_with("goal" => "guided", "start_level" => "zero").language_step?).to(be(false))
      expect(user_with("start_level" => "characters").language_step?).to(be(false))
    end
  end

  describe "#setup_pending?" do
    it "is pending until the goal is known, and the starting point too unless the goal makes it optional" do
      expect(user_with({}).setup_pending?).to(be(true))
      expect(user_with("goal" => "tocfl").setup_pending?).to(be(true))
      expect(user_with("start_level" => "zero").setup_pending?).to(be(true))
    end

    it "is done once both are known, whether or not a language was chosen" do
      expect(user_with("goal" => "tocfl", "start_level" => "characters").setup_pending?).to(be(false))
      expect(user_with("goal" => "classes").setup_pending?).to(be(false))
    end
  end
end
