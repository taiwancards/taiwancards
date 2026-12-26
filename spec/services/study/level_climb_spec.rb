# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::LevelClimb do
  let(:user) { create(:user) }
  let(:words) {
    Array.new(10) { |index| create(:lexeme, kind: :word, text: "爬升#{index}", data: {"tocfl_level" => "Novice1"}) }
  }

  before do
    use_starter_fixture
    Learn::Starter.new(user).skip!
  end

  def first_answer(lexeme, rating, at: 1.minute.ago)
    memory = LexemeMemory.create!(lexeme:, user:, facet: :recognition, activated_at: at)
    LexemeReview.create!(
      lexeme_memory: memory,
      lexeme:,
      user:,
      facet: :recognition,
      rating: Fsrs::Scheduler::RATINGS.fetch(rating),
      reviewed_at: at,
      state_before: LexemeMemory.states[:unseen]
    )
  end

  def answer(easy:, of: 10, at: 1.minute.ago, lexemes: words)
    lexemes.first(of).each_with_index { |word, index| first_answer(word, index < easy ? :easy : :good, at:) }
  end

  def leveled(kind, count, prefix)
    Array.new(count) { |index|
      create(:lexeme, kind:, text: "#{prefix}#{index}", data: {"tocfl_level" => "Novice1", "facets" => ["recognition"]})
    }
  end

  it "moves a learner up one level once eight of the last ten new words were easy" do
    answer(easy: 8)

    expect(described_class.new(user).call).to(eq(:raised))
    expect(user.reload.level).to(eq("1"))
    expect(user.level_set_at).to(be_within(5.seconds).of(Time.current))
  end

  it "changes only the level and its timestamp, marking nothing as known" do
    answer(easy: 8)
    untouched = create(:lexeme, kind: :word, text: "未學", data: {"tocfl_level" => "Novice1"})
    rows = LexemeMemory.owned_by(user).order(:id).pluck(:id, :state, :due_at)
    prefs = user.reload.prefs

    expect(described_class.new(user).call).to(eq(:raised))
    expect(LexemeMemory.owned_by(user).order(:id).pluck(:id, :state, :due_at)).to(eq(rows))
    expect(LexemeMemory.owned_by(user).where(lexeme: untouched)).to(be_empty)
    expect(user.reload.prefs.except("level", "level_set_at")).to(eq(prefs.except("level", "level_set_at")))
  end

  it "counts characters as evidence" do
    answer(easy: 10, lexemes: leveled(:character, 10, "字"))

    expect(described_class.new(user).call).to(eq(:raised))
  end

  it "does not count grammar points" do
    answer(easy: 10, lexemes: leveled(:grammar, 10, "法"))
    answer(easy: 9, of: 9)

    expect(described_class.new(user).call).to(be_nil)
    expect(user.reload.level_grade).to(eq(0))
  end

  it "stays put with seven easy answers out of ten" do
    answer(easy: 7)

    expect(described_class.new(user).call).to(be_nil)
    expect(user.reload.level_grade).to(eq(0))
  end

  it "waits for ten first answers" do
    answer(easy: 9, of: 9)

    expect(described_class.new(user).call).to(be_nil)
  end

  it "counts only the first answer a word ever got" do
    answer(easy: 7)
    words.last(3).each do |word|
      memory = LexemeMemory.find_by!(lexeme: word, user:)
      LexemeReview.create!(
        lexeme_memory: memory,
        lexeme: word,
        user:,
        facet: :recognition,
        rating: Fsrs::Scheduler::RATINGS[:easy],
        reviewed_at: Time.current,
        state_before: LexemeMemory.states[:unseen]
      )
    end

    expect(described_class.new(user).call).to(be_nil)
  end

  it "ignores answers given before the level last changed" do
    answer(easy: 10, at: 2.days.ago)
    user.update!(prefs: user.prefs.merge("level_set_at" => 1.day.ago.iso8601))

    expect(described_class.new(user).call).to(be_nil)
  end

  it "listens only to the last month's answers" do
    answer(easy: 10, at: (described_class::RECENT_DAYS + 1).days.ago)

    expect(described_class.new(user).call).to(be_nil)

    fresh = Array.new(10) { |index|
      create(:lexeme, kind: :word, text: "近來#{index}", data: {"tocfl_level" => "Novice1"})
    }
    fresh.each { |word| first_answer(word, :easy, at: 1.day.ago) }

    expect(described_class.new(user).call).to(eq(:raised))
  end

  it "learns nothing from easy words at or below the learner's level" do
    user.level = "1"
    user.save!
    user.update!(prefs: user.prefs.merge("level_set_at" => 1.day.ago.iso8601))
    answer(easy: 10)

    expect(described_class.new(user).call).to(be_nil)
  end

  it "never moves past the top level" do
    user.level = User::LEVELS.last
    user.save!
    tops = Array.new(10) { |index| create(:lexeme, kind: :word, text: "頂#{index}", data: {"tbcl_grade" => 8}) }
    tops.each { |word| first_answer(word, :easy) }

    expect(described_class.new(user).call).to(be_nil)
    expect(user.reload.level).to(eq(User::LEVELS.last))
  end

  it "never moves a learner down, however many words were new to them" do
    user.level = "2"
    user.save!
    user.update!(prefs: user.prefs.merge("level_set_at" => 1.day.ago.iso8601))
    hard = Array.new(10) { |index| create(:lexeme, kind: :word, text: "難#{index}", data: {"tocfl_level" => "A1"}) }
    hard.each { |word| first_answer(word, :again) }

    expect(described_class.new(user).call).to(be_nil)
    expect(user.reload.level).to(eq("2"))
  end

  context("with the pre-course underway") do
    let(:user) { create(:user, prefs: {"goal" => "guided", "start_level" => "zero"}) }

    before { Learn::Starter.new(user).restore! }

    it "keeps the level and offers a way to skip ahead instead while the pre-course is only offered" do
      answer(easy: 10)

      expect(Learn::Starter.new(user).state).to(eq(:offered))
      expect(described_class.new(user).call).to(eq(:skip_hint))
      expect(user.reload.level_grade).to(eq(0))
      expect(Learn::Starter.new(user)).to(be_underway)
    end

    it "does the same partway through the pre-course" do
      finish_starter(user, "hello")
      answer(easy: 10)

      expect(Learn::Starter.new(user).state).to(eq(:in_progress))
      expect(described_class.new(user).call).to(eq(:skip_hint))
      expect(user.reload.level_grade).to(eq(0))
    end

    it "offers the way to skip ahead at most once a week" do
      answer(easy: 10)

      expect(described_class.new(user).call).to(eq(:skip_hint))
      expect(described_class.new(user.reload, now: 6.days.from_now).call).to(be_nil)
      expect(described_class.new(user.reload, now: 7.days.from_now + 1.minute).call).to(eq(:skip_hint))
    end
  end
end
