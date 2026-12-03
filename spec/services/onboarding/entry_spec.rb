# frozen_string_literal: true

require "rails_helper"

RSpec.describe Onboarding::Entry do
  def user_with(prefs) = build(:user, prefs:)

  def step(user, door: nil) = described_class.new(user:, door:).step

  describe "#step" do
    it "asks a guest to sign in, whatever is waiting" do
      expect(step(nil)).to(eq(:sign_in))
      expect(step(nil, door: "words")).to(eq(:sign_in))
    end

    it "asks a newcomer for the language before the door, even with a goal from the door" do
      expect(step(user_with("entry_door" => "words", "goal" => "classes"), door: "words")).to(eq(:language))
      expect(step(user_with("entry_door" => "exam", "goal" => "tocfl"), door: "exam")).to(eq(:language))
      expect(step(user_with({}))).to(eq(:language))
    end

    it "goes through the door once the language is known" do
      expect(step(user_with("entry_door" => "text", "language_chosen" => true), door: "text")).to(eq(:door))
    end

    it "takes an account that finished the old questionnaire through a door without asking the language" do
      settled = user_with("goal" => "guided", "start_level" => "zero")

      expect(step(settled, door: "exam")).to(eq(:door))
      expect(step(settled)).to(eq(:home))
    end

    it "sends someone with a language and no door home, set up or not" do
      expect(step(user_with("language_chosen" => true))).to(eq(:home))
      expect(step(user_with("entry_door" => "lookup", "language_chosen" => true))).to(eq(:home))
    end

    it "ignores a door it does not know" do
      settled = user_with("language_chosen" => true)

      expect(described_class.new(user: settled, door: "admin").door).to(be_nil)
      expect(step(settled, door: "admin")).to(eq(:home))
    end

    it "only ever answers with one of its steps, and reaches every one of them" do
      users = [
        nil,
        user_with({}),
        user_with("language_chosen" => true),
        user_with("start_level" => "zero"),
        user_with("entry_door" => "words", "goal" => "classes")
      ]
      doors = [nil, *described_class::DOORS]

      steps = users.product(doors).map { |user, door| step(user, door:) }

      expect(steps.to_set).to(eq(described_class::STEPS.to_set))
    end
  end

  describe ".admit" do
    it "remembers the door and infers the goal from it, but never the language" do
      exam = described_class.admit(create(:user, :new_arrival), door: "exam")
      words = described_class.admit(create(:user, :new_arrival), door: "words")

      expect(exam.reload.prefs).to(eq("entry_door" => "exam", "goal" => "tocfl"))
      expect(words.reload.prefs).to(eq("entry_door" => "words", "goal" => "classes"))
      expect([exam.language_step?, words.language_step?]).to(eq([true, true]))
    end

    it "gives a reader or a dictionary newcomer no goal yet" do
      text = described_class.admit(create(:user, :new_arrival), door: "text")
      lookup = described_class.admit(create(:user, :new_arrival), door: "lookup")

      expect([text.reload.goal, lookup.reload.goal]).to(eq([nil, nil]))
      expect([text.entry_door, lookup.entry_door]).to(eq(%w[text lookup]))
    end

    it "leaves an account alone when there was no door" do
      user = create(:user, :new_arrival)

      described_class.admit(user, door: nil)

      expect(user.reload.prefs).to(eq({}))
    end
  end

  describe ".door_behind" do
    it "reads the door from the page a sign-in returns to" do
      expect(described_class.door_behind("/ru/doors/words/continue")).to(eq("words"))
      expect(described_class.door_behind("/en/doors/lookup/continue?q=xuexiao")).to(eq("lookup"))
      expect(described_class.door_behind("/en/doors/exam/continue?paper=a-set1-reading")).to(eq("exam"))
      expect(described_class.door_behind("/vi/exams")).to(eq("exam"))
      expect(described_class.door_behind("/en/doors/text")).to(eq("text"))
    end

    it "finds no door behind other pages, foreign addresses or nothing" do
      expect(described_class.door_behind("/en/dict/學校")).to(be_nil)
      expect(described_class.door_behind("/en/desk")).to(be_nil)
      expect(described_class.door_behind("/nowhere/at/all")).to(be_nil)
      expect(described_class.door_behind(nil)).to(be_nil)
    end
  end
end
