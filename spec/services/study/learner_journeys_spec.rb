# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Learner journeys across days" do
  let(:start) { Time.zone.local(2026, 12, 7, 9, 0) }
  let(:processor) {
    Lexemes::ReviewProcessor.new(
      scheduler: Fsrs::Scheduler.new(parameters: Fsrs::Parameters.default(enable_fuzzing: false))
    )
  }

  before do
    travel_to(start)
    use_starter_fixture
    allow(Huayu::MoeAudio).to(receive(:for).and_return(nil))
    lexicon
  end

  after { Current.reset }

  def lexicon
    @words = Array.new(40) do |index|
      parent = create(
        :lexeme,
        kind: :word,
        text: "詞#{index}",
        data: {"tocfl_level" => "Novice1", "freq_rank" => index + 1}
      )
      2.times do |position|
        child = create(:lexeme, kind: :character, text: "字#{index}#{position}", data: {"tocfl_level" => "Novice1"})
        LexemeLink.create!(parent:, child:, position:)
      end

      parent
    end

    @upper = Array.new(20) do |index|
      create(:lexeme, kind: :word, text: "高#{index}", data: {"tocfl_level" => "Novice2", "freq_rank" => 100 + index})
    end
  end

  def learner(level: "zero", goal: "guided")
    user = create(:user, prefs: {"language_chosen" => true})
    Onboarding::Start.new(user, goal:, level:, known: "zero").call
    user.reload
  end

  def rating_for(memory, showing)
    showing.zero? && ((memory.lexeme_id + memory.reps) % 10).zero? ? "again" : "good"
  end

  def sit(user, mode: "today", at: Time.current)
    travel_to(at)
    Current.user = user
    state = Study::Run.start(mode:, random: Random.new(1)).state
    tokens = Study::Run.unpack_cards(state["cards"])
    cards = classify(user, tokens)
    shown = Hash.new(0)
    while (token = Study::Run.resume(state).head)
      lexeme_id, facet = token.split(":")
      memory = LexemeMemory.owned_by(user).find_by!(lexeme_id:, facet: LexemeMemory.facets[facet])
      processor.call(memory, rating: rating_for(memory, shown[token]), session_id: state["sid"])
      shown[token] += 1
      travel(8.seconds)
    end

    cards
  end

  def classify(user, tokens)
    pairs = tokens.map { |token| token.split(":").then { |id, facet| [id.to_i, facet] } }
    rows = LexemeMemory.owned_by(user).where(lexeme_id: pairs.map(&:first)).pluck(:lexeme_id, :facet, :state)
    studied = rows.reject { |_, _, state| state == "unseen" }.to_set(&:first)
    states = rows.to_h { |id, facet, state| [[id, facet], state] }
    answered = LexemeReview.where(user:, lexeme_id: pairs.map(&:first)).distinct.pluck(:lexeme_id).to_set

    pairs.map do |id, facet|
      kind = if states[[id, facet]] != "unseen"
        :due
      elsif studied.include?(id)
        :deepen
      else
        :new
      end

      {lexeme_id: id, facet:, kind:, answered: answered.include?(id)}
    end
  end

  def due_now(user) = Study::TodayDesk.new(user).summary[:due]

  def day(number) = start + (number - 1).days

  it "gives a beginner new material every day while the pile stays small" do
    user = learner
    size = Study::Preferences.for(user).session_size
    news = []
    dues = []

    (1..10).each do |number|
      dues << Study::TodayDesk.new(user, now: day(number)).summary[:due]
      news << sit(user, at: day(number)).count { |card| card[:kind] == :new }
    end

    expect(news).to(all(be_positive))
    expect(dues.max).to(be <= size)
  end

  it "serves a word the learner added from the dictionary" do
    user = learner(level: "1")
    added = create(:lexeme, kind: :word, text: "經濟", data: {"tocfl_level" => "B1", "freq_rank" => 3_000})
    sit(user, at: day(1))
    travel_to(day(1) + 1.hour)
    Lexemes::Activator.new(user:).call(added)

    served = (2..3).flat_map { |number| sit(user, at: day(number)) }

    expect(served.map { |card| card[:lexeme_id] }).to(include(added.id))
  end

  it "deepens only the words a placed learner has answered" do
    user = learner(level: "1")
    placed = LexemeMemory.owned_by(user).where.not(state: :unseen).distinct.pluck(:lexeme_id)

    deepened = (1..10).flat_map { |number| sit(user, at: day(number)) }.select { |card| card[:kind] == :deepen }

    expect(placed).not_to(be_empty)
    expect(deepened).not_to(be_empty)
    expect(deepened).to(all(include(answered: true)))
  end

  it "shows a class-goer the words of their deck, not the characters inside them" do
    user = learner(goal: "classes")
    deck = Collection.create!(user:, kind: :manual, name: "Lesson 5")
    deck.add_lexemes(@words.last(10).map(&:id))

    served = (1..3).flat_map { |number| sit(user, mode: "decks", at: day(number)) }

    expect(served.map { |card| card[:lexeme_id] }.uniq).to(all(be_in(@words.last(10).map(&:id))))
    expect(served.count { |card| card[:kind] == :new }).to(eq(10))
  end

  it "keeps giving a learner with a backlog some new material" do
    user = learner(level: "1")
    LexemeMemory.owned_by(user).where.not(state: :unseen).update_all(due_at: start - 1.day, reps: 3)
    backlog = due_now(user)

    news = (1..5).map { |number| sit(user, at: day(number)).count { |card| card[:kind] == :new } }

    expect(backlog).to(be > 3 * Study::Preferences.for(user).session_size)
    expect(news).to(all(be_positive))
  end
end
