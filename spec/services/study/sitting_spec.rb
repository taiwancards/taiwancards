# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::CardSet do
  let(:user) { create(:user) }
  let(:now) { Time.current.noon }

  before do
    Current.user = user
    allow(Huayu::MoeAudio).to(receive(:for).and_return(nil))
  end

  after { Current.reset }

  def picker(size: 12, limit: 500, reviews: 1_000, at: now, extra: [])
    described_class.new(
      user:,
      now: at,
      settings: instance_double(
        Study::Preferences,
        session_size: size,
        learn_ahead_minutes: 0,
        daily_new_limit: limit,
        daily_review_limit: reviews,
        daily_facets: described_class::SWIPE_FACETS + extra
      )
    )
  end

  def sitting(mode = "daily", size: 12, limit: 500, reviews: 1_000, at: now, extra: [], **)
    picker(size:, limit:, reviews:, at:, extra:).sitting(mode:, **)
  end

  def word(text, rank = 100) = create(:lexeme, kind: :word, text:, data: {"freq_rank" => rank})

  def character(text) = create(:lexeme, kind: :character, text:)

  def spoken(text)
    source = ContentSource.find_or_create_by!(slug: "spoken") do |created|
      created.assign_attributes(
        name: "Spoken",
        license_commercial: true,
        register: :colloquial,
        enabled: true,
        enabled_for_admins: true,
        attribution: "Spoken."
      )
    end

    sentence = Lexeme.new(kind: :sentence, text:, meanings: {"en" => "I drink."}, data: {"audio" => "cv"})
    sentence.lexeme_content_sources.build(content_source: source)
    sentence.save!
    sentence
  end

  def remember(lexeme, facet, due_at:, stability: 10.0, last_reviewed_at: now - 5.days, state: :review, answered: true)
    memory = LexemeMemory.create!(
      user:,
      lexeme:,
      facet:,
      state:,
      stability:,
      difficulty: 5,
      reps: 1,
      due_at:,
      last_reviewed_at:,
      activated_at: now - 30.days
    )
    if answered
      LexemeReview.create!(
        lexeme_memory: memory,
        lexeme:,
        user:,
        facet:,
        rating: Fsrs::Scheduler::RATINGS[:good],
        reviewed_at: last_reviewed_at || (now - 5.days),
        state_before: LexemeMemory.states[:unseen]
      )
    end

    memory
  end

  def known(lexeme, *facets, due_at: now + 10.days, answered: true)
    facets.each { |facet| remember(lexeme, facet, due_at:, answered:) }
    lexeme
  end

  def start(lexeme, *facets)
    facets.each { |facet| LexemeMemory.create!(user:, lexeme:, facet:, activated_at: now - 1.day) }
    lexeme
  end

  def backlog(count, facets: %w[recognition production reading])
    Array.new(count) { |index| known(word("舊#{index}"), *facets, due_at: now - 1.day) }
  end

  def ids(tokens) = tokens.map { |token| token.split(":").first.to_i }.uniq

  def token(lexeme, facet) = "#{lexeme.id}:#{facet}"

  def facets_of(tokens) = tokens.map { |item| item.split(":").last }

  def new_words(count) = Array.new(count) { |index| word("新#{index}", index + 1) }

  def deepening_words(count)
    Array.new(count) { |index| start(known(word("深#{index}", 500 + index), "recognition"), "reading") }
  end

  def scheduler = Fsrs::Scheduler.new(parameters: Fsrs::Parameters.default(enable_fuzzing: false))

  def answer(lexeme, facet, rating, at: now)
    memory = LexemeMemory.owned_by(user).find_by!(lexeme:, facet:)
    Lexemes::ReviewProcessor.new(scheduler:).call(memory, rating:, now: at)
  end

  def answer_all(tokens, rating = "good", at: now)
    tokens.each do |item|
      lexeme_id, facet = item.split(":")
      answer(Lexeme.find(lexeme_id), facet, rating, at:)
    end
  end

  describe "what counts as a card" do
    it "deals the one due facet of a word and none of its resting facets" do
      water = known(word("喝水"), "production", "reading")
      remember(water, "recognition", due_at: now - 1.hour)

      expect(sitting).to(eq([token(water, "recognition")]))
    end

    it "never deals a studied card that is not due, nor any card of a word whose memory is inactive" do
      known(word("休息"), "recognition", "production", "reading")
      dormant = word("沉睡")
      LexemeMemory.create!(user:, lexeme: dormant, facet: :recognition, activated_at: nil)
      LexemeMemory.create!(user:, lexeme: dormant, facet: :production, state: :review, activated_at: nil)

      expect(sitting).to(be_empty)
      expect(LexemeMemory.owned_by(user).where(lexeme: dormant, activated_at: nil).count).to(eq(2))
    end

    it "deals a word's fresh characters with it, first facet only, and leaves its studied ones alone" do
      school = word("學校")
      learned = known(character("學"), "recognition", "reading")
      fresh = character("校")
      [learned, fresh].each_with_index { |child, position| LexemeLink.create!(parent: school, child:, position:) }

      tokens = sitting(size: 20)

      expect(tokens).to(contain_exactly(token(school, "recognition"), token(fresh, "recognition")))
      expect(LexemeMemory.active.owned_by(user).where(lexeme: fresh).pluck(:facet)).to(
        match_array(%w[recognition reading])
      )
    end

    it "leaves every card of the sitting with an active memory row" do
      backlog(2)
      start(word("開始"), "recognition")
      school = word("學校", 1)
      LexemeLink.create!(parent: school, child: character("校"), position: 0)

      tokens = sitting(size: 20)
      rows = LexemeMemory.active.owned_by(user).pluck(:lexeme_id, :facet).map { |id, facet| "#{id}:#{facet}" }

      expect(tokens.size).to(be > 6)
      expect(rows).to(include(*tokens))
    end
  end

  describe "the size of a sitting" do
    it "counts cards, not words, in every mode" do
      words = backlog(10)
      desk = Collection.create!(kind: :manual, name: "Mine", user:)
      desk.add_lexemes(words.map(&:id))

      sizes = %w[daily today decks desk].index_with do |mode|
        sitting(mode, size: 5, collection: (desk if mode == "desk")).size
      end

      expect(sizes).to(eq("daily" => 5, "today" => 5, "decks" => 5, "desk" => 5))
      expect(picker(size: 5).sitting(mode: "daily", size: 7).size).to(eq(7))
    end

    it "lets only the daily mode take a size from the request" do
      backlog(10)

      expect(picker(size: 5).sitting(mode: "today", size: "7").size).to(eq(5))
      expect(picker(size: 5).sitting(mode: "today", size: "").size).to(eq(5))
      expect(picker(size: 5).sitting(mode: "daily", size: "").size).to(eq(5))
    end

    it "caps a sitting of new words too" do
      Array.new(10) { |index| word("新#{index}", index + 1) }

      expect(sitting(size: 5).size).to(eq(5))
    end
  end

  describe "the room kept for new material" do
    it "keeps a tenth of the sitting for new cards when the backlog would fill it" do
      old = backlog(20).map(&:id)
      Array.new(5) { |index| word("新#{index}", index + 1) }

      tokens = sitting(size: 20)

      expect(tokens.size).to(eq(20))
      expect(tokens.count { |item| old.include?(item.split(":").first.to_i) }).to(eq(18))
    end

    it "gives the whole sitting to the backlog when nothing new is waiting" do
      old = backlog(10).map(&:id)

      expect(ids(sitting(size: 10))).to(all(be_in(old)))
      expect(sitting(size: 10).size).to(eq(10))
    end

    it "gives a never-shown activated word half of the pool's slots, the odd slot to the pool" do
      started = start(word("開始", 900), "production", "reading")
      common = word("常用", 1)

      expect(sitting(size: 1)).to(eq([token(common, "recognition")]))
      expect(ids(sitting(size: 2))).to(contain_exactly(common.id, started.id))
    end

    it "brings a new card that did not fit back in the next sitting" do
      school = word("學校", 900)
      fresh = character("校")
      LexemeLink.create!(parent: school, child: fresh, position: 0)

      served = sitting(size: 1)
      LexemeMemory
        .owned_by(user)
        .where(lexeme: school, facet: :recognition)
        .update_all(state: LexemeMemory.states[:learning], due_at: now + 1.day)

      expect(served).to(eq([token(school, "recognition")]))
      expect(LexemeMemory.owned_by(user).where(lexeme: fresh)).to(be_empty)
      expect(sitting(size: 1)).to(eq([token(fresh, "recognition")]))
    end

    context("when a new word brings its characters") do
      def compound(text, rank, *chars)
        parent = word(text, rank)
        chars.each_with_index { |char, position| LexemeLink.create!(parent:, child: character(char), position:) }
        parent
      end

      def served_texts(size, mode = "daily") = Lexeme.where(id: ids(sitting(mode, size:))).pluck(:text)

      let!(:lexemes) { [compound("學校", 1, "學", "校"), compound("再見", 2, "再", "見"), word("你們", 3)] }

      before do
        word("填空", 4)
        use_starter_fixture
        Learn::Starter.new(user).skip!
      end

      it "serves the characters together with their word" do
        expect(served_texts(3)).to(match_array(%w[學 校 學校]))
      end

      it "skips a group that does not fit and keeps filling with the ones after it" do
        expect(served_texts(4)).to(match_array(%w[學 校 學校 你們]))
      end

      it "serves only the word when its group is larger than the whole sitting, leaving the characters for later" do
        expect(served_texts(2)).to(match_array(%w[學校 再見]))
        expect(LexemeMemory.owned_by(user).joins(:lexeme).where(lexemes: {text: %w[學 校 再 見]})).to(be_empty)
      end

      it "serves the deck's own words without their characters in a decks sitting" do
        Collection.create!(kind: :manual, name: "Mine", user:).add_lexemes(lexemes.map(&:id))

        expect(served_texts(6, "decks")).to(match_array(%w[學校 再見 你們]))
      end
    end
  end

  describe "which due cards come first" do
    it "takes the least overdue relative to stability first, then falls back to the due date" do
      steady = remember(
        word("穩"),
        "recognition",
        due_at: now - 1.hour,
        stability: 100.0,
        last_reviewed_at: now - 10.days
      )
      shaky = remember(
        word("晃"),
        "recognition",
        due_at: now - 3.days,
        stability: 5.0,
        last_reviewed_at: now - 10.days
      )
      unknown = remember(word("謎"), "recognition", due_at: now - 2.days, stability: nil)
      unreviewed = remember(word("初"), "recognition", due_at: now - 1.day, stability: 3.0, last_reviewed_at: nil)
      [steady, shaky, unknown, unreviewed].each { |memory| known(memory.lexeme, "production", "reading") }
      order = [steady, shaky, unknown, unreviewed].map(&:lexeme_id)

      picked = (1..4).map { |size| ids(sitting(size:)).sort }

      expect(picked).to(eq((1..4).map { |size| order.first(size).sort }))
    end

    it "puts the learner's own forgotten cards before words the placement test marked as known" do
      seeded = remember(
        word("測"),
        "recognition",
        due_at: now - 1.day,
        stability: 45.0,
        last_reviewed_at: now - 46.days,
        answered: false
      )
      forgotten = remember(
        word("忘"),
        "recognition",
        due_at: now - 20.days,
        stability: 2.0,
        last_reviewed_at: now - 22.days
      )
      [seeded, forgotten].each { |memory| known(memory.lexeme, "production", "reading") }

      expect(ids(sitting(size: 1))).to(eq([forgotten.lexeme_id]))
    end
  end

  describe "a desk sitting" do
    let(:desk) { Collection.create!(kind: :manual, name: "Desk", user:, settings: {"facets" => %w[recognition]}) }

    it "reviews only the desk's members in the desk's facets" do
      member = word("成員")
      other_facet = word("別面")
      outsider = word("外人")
      desk.add_lexemes([member.id, other_facet.id])
      remember(member, "recognition", due_at: now - 1.hour)
      remember(other_facet, "production", due_at: now - 1.hour)
      remember(other_facet, "recognition", due_at: now + 5.days)
      remember(outsider, "recognition", due_at: now - 1.hour)

      expect(sitting("desk", collection: desk)).to(eq([token(member, "recognition")]))
    end

    it "introduces a facet the desk trains even when the word was studied elsewhere" do
      desk.update!(settings: {"facets" => %w[recognition tone]})
      elsewhere = known(word("學過"), "recognition", "production")
      done = known(word("學完"), "recognition", "tone")
      desk.add_lexemes([elsewhere.id, done.id])

      expect(sitting("desk", collection: desk)).to(eq([token(elsewhere, "tone")]))
    end

    it "walks past members that have nothing new for the desk" do
      desk.update!(settings: {"facets" => %w[recognition production]})
      learned = known(character("學"), "recognition")
      fresh = word("新詞")
      desk.add_lexemes([learned.id, fresh.id])

      expect(ids(sitting("desk", size: 1, collection: desk))).to(eq([fresh.id]))
    end
  end

  describe "the order of a sitting" do
    before { backlog(8) }

    it "shuffles the due words by the given random source" do
      first = sitting(random: Random.new(1))

      expect(sitting(random: Random.new(1))).to(eq(first))
      expect(sitting(random: Random.new(2))).not_to(eq(first))
      expect(sitting(random: Random.new(2))).to(match_array(first))
    end

    it "seats new words among the due ones rather than first or last" do
      fresh = Array.new(2) { |index| word("新#{index}", index + 1).id }

      tokens = sitting(size: 10, random: Random.new(3))
      first_new = tokens.index { |item| fresh.include?(item.split(":").first.to_i) }

      expect(first_new).to(be_between(1, tokens.size - 2))
    end
  end

  describe "one facet at a time" do
    it "lets a brand-new word in with its recognition card and keeps its other facets unseen" do
      water = word("喝水")

      expect(sitting).to(eq([token(water, "recognition")]))
      rows = LexemeMemory.active.owned_by(user).where(lexeme: water)
      expect(rows.pluck(:facet)).to(match_array(%w[recognition production reading]))
      expect(rows.pluck(:state).uniq).to(eq(["unseen"]))
    end

    it "lets a sentence in with its listening card" do
      allow(Huayu::ListeningClips).to(receive(:for_text).and_return("clip.mp3"))
      drink = known(word("喝"), "recognition", "production", "reading")
      sentence = spoken("我喝。")
      SentenceProfile.create!(lexeme: sentence, tocfl_index: 1, tbcl_index: 1, difficulty: 100)
      SentenceWord.create!(sentence:, lexeme: drink, gdex: 500)

      expect(sitting).to(eq([token(sentence, "listening")]))
    end

    it "skips a sentence whose recording is gone and offers the next one" do
      allow(Huayu::ListeningClips).to(receive(:for_text)) { |text| text == "我喝。" ? nil : "clip.mp3" }
      drink = known(word("喝"), "recognition", "production", "reading")
      silent, voiced = %w[我喝。 我喝水。].map do |text|
        sentence = spoken(text)
        SentenceProfile.create!(lexeme: sentence, tocfl_index: 1, tbcl_index: 1, difficulty: 100)
        SentenceWord.create!(sentence:, lexeme: drink, gdex: 500)
        sentence
      end

      expect(sitting(size: 4)).to(eq([token(voiced, "listening")]))
      expect(silent.id).to(be < voiced.id)
    end

    it "opens reading once recognition settles, and listening only once reading has too" do
      allow(Huayu::MoeAudio).to(receive(:for).and_return("clip.mp3"))
      water = word("喝水")

      expect(sitting).to(eq([token(water, "recognition")]))
      answer(water, :recognition, "good")
      expect(sitting(at: now + 1.minute)).to(be_empty)
      answer(water, :recognition, "good", at: now + 10.minutes)
      expect(sitting(at: now + 11.minutes)).to(eq([token(water, "reading")]))
      answer(water, :reading, "good", at: now + 11.minutes)
      expect(sitting(at: now + 12.minutes)).to(be_empty)
      answer(water, :reading, "good", at: now + 21.minutes)
      expect(sitting(at: now + 22.minutes)).to(eq([token(water, "listening")]))
    end

    it "keeps production shut on the day of a first good and opens it after an easy or on a later day" do
      calm = word("安靜", 1)
      bold = word("大膽", 2)

      expect(sitting(size: 2)).to(contain_exactly(token(calm, "recognition"), token(bold, "recognition")))
      answer(calm, :recognition, "good")
      answer(calm, :recognition, "good", at: now + 10.minutes)
      answer(bold, :recognition, "easy")
      answer(calm, :reading, "good", at: now + 11.minutes)
      answer(calm, :reading, "good", at: now + 21.minutes)
      answer(bold, :reading, "easy", at: now + 11.minutes)

      expect(sitting(at: now + 1.hour)).to(eq([token(bold, "production")]))

      expect(sitting(at: now + 1.day)).to(include(token(calm, "production")))
    end

    it "keeps a placed word out of deepening until the learner has answered it, then behind the words learned here" do
      placed = known(word("已知", 1), "recognition", "reading", answered: false)
      start(placed, "production")
      learned = deepening_words(1).first

      expect(sitting).to(eq([token(learned, "reading")]))

      answer(placed, :recognition, "good")

      expect(sitting(size: 1)).to(eq([token(learned, "reading")]))
      expect(sitting).to(include(token(placed, "production")))
    end

    it "teaches the reading of a word whose meaning alone was marked as known" do
      seen = word("看過", 1)
      Lexemes::KnownMarker.new(user, now:).know_meaning([seen])

      expect(sitting).to(eq([token(seen, "reading")]))

      answer(seen, :reading, "again")
      expect(sitting(at: now + 2.minutes)).to(eq([token(seen, "reading")]))
    end

    it "adds tone and writing once a word is read, only for the learner who asked for them" do
      drink = word("喝水")
      %w[recognition reading].each { |facet| remember(drink, facet, due_at: now + 2.days, stability: 3.0) }
      start(drink, "production", "tone", "writing")

      expect(sitting).to(be_empty)
      expect(sitting(extra: %w[tone])).to(eq([token(drink, "tone")]))
      expect(sitting("decks", extra: %w[tone])).to(be_empty)

      Collection.create!(kind: :manual, name: "Drinks", user:).add_lexemes([drink.id])
      expect(sitting("decks", extra: %w[tone])).to(eq([token(drink, "tone")]))

      remember(drink, "listening", due_at: now + 5.days)
      LexemeMemory.find_by!(user:, lexeme: drink, facet: :tone).update!(state: :learning, due_at: now + 1.day)
      expect(sitting(extra: %w[tone writing])).to(be_empty)

      LexemeMemory.find_by!(user:, lexeme: drink, facet: :tone).update!(state: :review, due_at: now + 5.days)
      expect(sitting(extra: %w[tone writing])).to(eq([token(drink, "writing")]))
    end

    it "holds the later facets back while an earlier one is learning or relearning" do
      %i[learning relearning].each_with_index do |state, index|
        lexeme = word("忘#{index}")
        remember(lexeme, "recognition", state:, due_at: now + 1.day)
        start(lexeme, "reading", "production")
      end

      expect(sitting).to(be_empty)
    end

    it "keeps production shut while an earlier facet is settled but still weak" do
      weak = known(word("弱"), "recognition")
      remember(weak, "reading", due_at: now + 1.day, stability: described_class::PRODUCTION_STABILITY_DAYS - 0.1)
      start(weak, "production")

      expect(sitting).to(be_empty)

      LexemeMemory.owned_by(user).where(lexeme: weak, facet: :reading).update_all(stability: 6.0)

      expect(sitting).to(eq([token(weak, "production")]))
    end
  end

  describe "how the fresh room is shared" do
    it "gives half the room to deepening, rounding up, and the rest to new words" do
      deepening_words(4)
      new_words(4)

      expect(facets_of(sitting(size: 5)).tally).to(eq("reading" => 3, "recognition" => 2))
    end

    it "hands unused deepening room to new words" do
      deepening_words(1)
      new_words(6)

      expect(facets_of(sitting(size: 5)).tally).to(eq("reading" => 1, "recognition" => 4))
    end

    it "hands unused new-word room to deepening, whether nothing new is left or the allowance is spent" do
      deepening_words(6)

      expect(facets_of(sitting(size: 5)).tally).to(eq("reading" => 5))

      new_words(6)

      expect(facets_of(sitting(size: 5, limit: 0)).tally).to(eq("reading" => 5))
    end
  end

  describe "the daily limit of reviews" do
    let!(:waiting) { backlog(6, facets: %w[recognition]) }

    it "deals only what is left of the day and holds the rest until tomorrow" do
      first = sitting(size: 12, limit: 0, reviews: 4)
      expect(first.size).to(eq(4))

      answer_all(first)
      expect(sitting(size: 12, limit: 0, reviews: 4, at: now + 1.minute)).to(be_empty)
      expect(facets_of(sitting(size: 12, limit: 0, reviews: 4, at: now + 1.day)).count("recognition")).to(eq(2))
    end

    it "still brings back a card forgotten today" do
      answer(waiting.first, :recognition, "again")

      expect(sitting(size: 12, limit: 0, reviews: 1, at: now + 11.minutes)).to(
        eq([token(waiting.first, "recognition")])
      )
    end

    it "steps aside when the learner asks to continue anyway" do
      expect(sitting(size: 12, limit: 0, reviews: 4, beyond_limit: "all").size).to(eq(6))
    end

    it "lifts only the limit of reviews when the learner goes on with reviews" do
      new_words(3)

      expect(sitting(size: 12, limit: 0, reviews: 4, beyond_limit: "reviews").size).to(eq(6))
    end

    it "does not touch a sitting over a deck the learner opened" do
      deck = Collection.create!(kind: :manual, name: "Mine", user:)
      deck.add_lexemes(waiting.map(&:id))

      expect(facets_of(sitting("desk", size: 12, collection: deck, reviews: 4)).count("recognition")).to(eq(6))
    end
  end

  describe "the daily allowance of new words" do
    it "stops new words at the limit while due and deepening cards keep coming" do
      fresh = new_words(5).map(&:id)
      deep = deepening_words(1).first
      due = known(word("到期", 901), "recognition", "production", "reading", due_at: now - 1.hour)

      first = sitting(size: 10, limit: 2)

      expect(first).to(include(token(due, "recognition"), token(deep, "reading")))
      expect(ids(first) & fresh).to(eq(fresh.first(2)))

      answer_all(first.select { |item| fresh.include?(item.split(":").first.to_i) })
      second = sitting(size: 10, limit: 2, at: now + 1.minute)

      expect(ids(second) & fresh).to(be_empty)
      expect(second).to(include(token(due, "recognition"), token(deep, "reading")))
    end

    context("with a study plan") do
      let(:scope) { Array.new(4) { |index| word("計畫#{index}", 100 + index) } }

      before do
        Collection
          .create!(kind: :tocfl, name: "TOCFL Novice 1", level_tag: "Novice1", position: 0)
          .add_lexemes(scope.map(&:id))
        StudyPlan.create!(user:, target_level: "Novice1", target_date: 2.days.from_now.to_date)
      end

      it "takes the plan's quota when it is above the setting" do
        expect(sitting("today", limit: 1).size).to(eq(2))
      end

      it "takes the setting when it is above the plan's quota, filling from the pool once the plan runs dry" do
        outside = new_words(2)

        expect(ids(sitting("today", limit: 6))).to(match_array(scope.map(&:id) + outside.map(&:id)))
      end

      it "still deals nothing new when the setting is zero" do
        expect(sitting("today", limit: 0)).to(be_empty)
      end
    end

    it "deals nothing new when the limit is zero" do
      new_words(3)

      expect(sitting(limit: 0)).to(be_empty)
    end

    it "lifts the limit for the one sitting the learner asks to continue anyway" do
      words = new_words(3)

      expect(sitting(limit: 0, beyond_limit: "all")).to(eq(words.map { |lexeme| token(lexeme, "recognition") }))
      expect(sitting(limit: 0)).to(be_empty)
    end

    it "leaves the learner's own decks unlimited" do
      words = new_words(2)
      Collection.create!(kind: :manual, name: "Mine", user:).add_lexemes(words.map(&:id))

      expect(sitting("decks", limit: 0)).to(match_array(words.map { |lexeme| token(lexeme, "recognition") }))
    end

    it "leaves a single desk unlimited" do
      words = new_words(2)
      desk = Collection.create!(kind: :manual, name: "Mine", user:)
      desk.add_lexemes(words.map(&:id))

      expect(ids(sitting("desk", limit: 0, collection: desk))).to(match_array(words.map(&:id)))
    end

    it "agrees with the daily load on how much is left" do
      user.write_prefs("study" => {"daily_new_limit" => 3, "session_size" => 10, "learn_ahead_minutes" => 0})
      user.save!
      new_words(5)

      first = described_class.new(user:, now:).sitting(mode: "daily")

      expect(first.size).to(eq(3))
      expect(Study::DailyLoad.new(user, now:).remaining).to(eq(3))

      answer_all(first)
      load = Study::DailyLoad.new(user, now:)

      expect([load.remaining, load.reached?]).to(eq([0, true]))
      expect(described_class.new(user:, now: now + 1.minute).sitting(mode: "daily")).to(be_empty)
    end
  end

  describe "where new words come from" do
    def lesson(slug, number, *texts, later: [])
      vocabulary = texts.map { |text| {"zh" => text, "pos" => "n.", "tier" => "list"} } +
        later.map { |text| {"zh" => text, "pos" => "n.", "tier" => "later"} }
      {"slug" => slug, "number" => number, "stage" => "novice1", "vocabulary" => vocabulary}
    end

    def phrases(count) = Array.new(count) { |index| create(:lexeme, kind: :phrase, text: "片語#{index}") }

    def deck(lexemes) = Collection.create!(kind: :manual, name: "Mine", user:).add_lexemes(lexemes.map(&:id))

    context("with completed lessons") do
      let!(:drink) { word("飲料", 900) }
      let!(:coffee) { word("咖啡", 901) }
      let!(:tea) { word("紅茶", 902) }
      before {
        word("以後", 903)
        use_course_fixture(
          CourseFixture::DATA.merge(
            "lessons" => [lesson("one", 1, "飲料", later: ["以後"]), lesson("two", 2, "咖啡", "紅茶", "學過")]
          )
        )
        use_starter_fixture
        Learn::Starter.new(user).skip!
        known(word("學過", 905), "recognition")
        start(word("開始", 800), "reading")
        CourseCompletion.create!(user:, slug: "#{Learn::Starter::PREFIX}goodbye", completed_at: 3.days.ago)
        CourseCompletion.create!(user:, slug: "one", completed_at: 2.days.ago)
        CourseCompletion.create!(user:, slug: "two", completed_at: 1.hour.ago)
      }

      let!(:bye) { word("再見", 904) }
      let!(:common) { word("常用", 1) }

      it "takes the words of the most recently completed lesson first, in lesson order" do
        expect(sitting(size: 2)).to(contain_exactly(token(coffee, "recognition"), token(tea, "recognition")))
      end

      it "goes on to older lessons and the pre-course, then to the pool, skipping what is studied" do
        expect(ids(sitting(size: 5))).to(contain_exactly(coffee.id, tea.id, drink.id, bye.id, common.id))
      end
    end

    context("with the pre-course underway") do
      let!(:you) { character("你") }
      let!(:good) { character("好") }
      let!(:hello) { word("你好", 900) }
      let!(:bye) { word("再見", 901) }

      before do
        use_starter_fixture
        word("常用", 1)
        create(
          :lexeme,
          kind: :grammar,
          text: "嗎",
          data: {"tbcl_grade" => 1, "grammar_slug" => "ma", "facets" => ["recognition"]}
        )
      end

      def grammar_served?(tokens) = Lexeme.exists?(id: ids(tokens), kind: :grammar)

      it "gives the pre-course words, in track order, half of the new slots and serves no grammar" do
        common = Lexeme.find_by!(text: "常用")

        expect(sitting(size: 2)).to(contain_exactly(token(you, "recognition"), token(common, "recognition")))
        expect(ids(sitting(size: 4))).to(contain_exactly(you.id, good.id, hello.id, common.id))
        expect(grammar_served?(sitting)).to(be(false))
      end

      it "returns to the usual sources once the pre-course is skipped" do
        Learn::Starter.new(user).skip!

        tokens = sitting

        expect(grammar_served?(tokens)).to(be(true))
        expect(ids(sitting(size: 1))).not_to(include(you.id, good.id, hello.id, bye.id))
      end

      it "keeps only the finished lessons' words once the pre-course is done" do
        finish_starter(user)

        tokens = sitting

        expect(grammar_served?(tokens)).to(be(true))
        expect(ids(tokens)).to(include(you.id, good.id, hello.id, bye.id))
      end

      it "leaves a learner who is not a beginner alone" do
        user.update!(level: "1")

        expect(grammar_served?(sitting)).to(be(true))
        expect(ids(sitting(size: 1))).not_to(include(you.id, good.id, hello.id, bye.id))
      end
    end

    context("with a longer pre-course") do
      let(:track) { Array.new(10) { |index| word("課#{index}", 2_000 + index) } }

      before do
        lesson = {"slug" => "long", "title" => {"en" => "Long"}, "symbols" => [], "capsule" => {}, "phrase" => nil}
        use_starter_fixture(
          "lessons" => [lesson.merge("words" => track.map { |lexeme| {"zh" => lexeme.text, "en" => lexeme.text} })]
        )
      end

      def leveled(count)
        Array.new(count) { |index|
          create(:lexeme, kind: :word, text: "級#{index}", data: {"tbcl_grade" => 1, "freq_rank" => index + 1})
        }
      end

      it "gives the pre-course half of the new slots and the usual sources the other half" do
        pool = leveled(6)

        served = ids(sitting(size: 10))

        expect(served & track.map(&:id)).to(eq(track.first(5).map(&:id)))
        expect(served & pool.map(&:id)).to(eq(pool.first(5).map(&:id)))
      end

      it "lets the pre-course fill every slot when nothing else is new" do
        expect(ids(sitting(size: 10))).to(match_array(track.map(&:id)))
      end

      it "keeps the pre-course in place when the pool's answers are easy, offering a way to skip ahead instead" do
        leveled(20)

        3.times { |round| answer_all(sitting(size: 10, at: now + round.hours), "easy", at: now + round.hours) }

        expect(Study::LevelClimb.new(user, now: now + 3.hours).call).to(eq(:skip_hint))
        expect(user.reload.level_grade).to(eq(0))
        expect(Learn::Starter.new(user)).to(be_underway)
      end
    end

    it "splits the rest between the learner's decks and the pool side, the odd slot to the decks" do
      mine = phrases(3)
      deck(mine)
      pool = new_words(3)
      started = start(word("開始", 800), "reading")

      expect(ids(sitting(size: 4))).to(contain_exactly(mine[0].id, mine[1].id, started.id, pool[0].id))
      expect(ids(sitting(size: 3))).to(contain_exactly(mine[0].id, mine[1].id, pool[0].id))
    end

    it "keeps the decks' half, shown or not, whatever waits on the pool side" do
      backlog = Array.new(6) { |index| start(word("舊開始#{index}", 800 + index), "reading") }
      mine = phrases(3)
      deck(mine)
      start(mine[0], "reading")

      served = ids(sitting(size: 4))

      expect(served.size).to(eq(4))
      expect(served & mine.map(&:id)).to(contain_exactly(mine[0].id, mine[1].id))
      expect(served & backlog.map(&:id)).to(include(backlog[0].id))
    end

    it "skips deck items that have no card in the sitting's facets" do
      allow(Huayu::ListeningClips).to(receive(:for_text).and_return(nil))
      silent = spoken("我喝水。")
      mine = phrases(2)
      deck([silent, *mine])
      pool = new_words(2)

      expect(ids(sitting(size: 2))).to(contain_exactly(mine[0].id, pool[0].id))
      expect(ids(sitting("decks", size: 2))).to(eq(mine.map(&:id)))
    end

    it "serves a decks sitting from the deck in deck order, started or not" do
      mine = phrases(3)
      deck(mine)
      start(mine[2], "reading")
      start(word("別處", 1), "reading")

      expect(ids(sitting("decks", size: 2))).to(eq(mine.first(2).map(&:id)))
    end

    it "lets the pool fill what the decks cannot" do
      mine = phrases(1)
      deck(mine)
      pool = new_words(4)

      expect(ids(sitting(size: 4))).to(contain_exactly(mine[0].id, *pool.first(3).map(&:id)))
    end

    it "lets the decks fill what the pool cannot" do
      mine = phrases(4)
      deck(mine)

      expect(ids(sitting(size: 4))).to(match_array(mine.map(&:id)))
    end
  end

  describe "words the learner added by hand" do
    def leveled(text, level, rank)
      create(
        :lexeme,
        kind: :word,
        text:,
        data: {"tbcl_grade" => level, "freq_rank" => rank}
      )
    end

    def add(lexeme, at:) = Lexemes::Activator.new(user:, now: at).call(lexeme)

    def old_never_shown(count)
      rows = Array.new(count) do |index|
        {
          kind: Lexeme.kinds[:word],
          text: "舊#{index}",
          data: {"tbcl_grade" => 5, "freq_rank" => index + 1},
          created_at: now,
          updated_at: now
        }
      end

      ids = Lexeme.insert_all(rows, returning: :id).rows.flatten
      LexemeMemory.insert_all(
        ids.map do |id|
          {
            user_id: user.id,
            lexeme_id: id,
            facet: LexemeMemory.facets[:recognition],
            activated_at: now - 1.year,
            created_at: now,
            updated_at: now
          }
        end
      )
      ids
    end

    before { user.update!(level: "1") }

    it "serves a word added above the learner's level in the first sitting with two new slots" do
      Array.new(4) { |index| leveled("今#{index}", 2, index + 1) }
      added = leveled("經濟", 5, 3_000)
      add(added, at: now - 1.hour)

      expect(ids(sitting(size: 2))).to(include(added.id))
    end

    it "keeps in-level pool words coming beside a thousand old never-shown words, the newest addition first" do
      old = old_never_shown(1_000)
      within = Array.new(3) { |index| leveled("今#{index}", 2, 900 + index) }
      recent = leveled("新加", 6, 5_000)
      add(recent, at: now - 1.minute)

      served = ids(sitting(size: 4))

      expect(served.size).to(eq(4))
      expect(served & within.map(&:id)).to(eq(within.first(2).map(&:id)))
      expect(served).to(include(recent.id))
      expect((served & old).size).to(eq(1))
    end

    it "lets the plan's words keep their share beside never-shown words" do
      Array.new(6) { |index| add(leveled("舊開始#{index}", 5, index + 1), at: now - 1.day) }
      planned = Array.new(4) { |index| leveled("計畫#{index}", 2, 900 + index) }
      Collection
        .create!(kind: :tocfl, name: "TOCFL Novice 1", level_tag: "Novice1", position: 0)
        .add_lexemes(planned.map(&:id))
      StudyPlan.create!(user:, target_level: "Novice1", target_date: 2.days.from_now.to_date)

      expect((ids(sitting("today", size: 4)) & planned.map(&:id)).size).to(eq(2))
      expect(ids(sitting("today", size: 1))).to(all(be_in(planned.map(&:id))))
    end

    it "leaves cram excluding every activated word, as before" do
      old_never_shown(2)
      fresh = leveled("新", 5, 9_999)

      expect(picker.select(mode: "cram", size: 2)).to(eq([fresh.id]))
    end
  end

  describe "a glyph with two entries" do
    before do
      use_starter_fixture
      Learn::Starter.new(user).skip!
    end

    it "serves the glyph once, whether it waits as a word or as a character" do
      twins = [word("你", 1), character("你")].map(&:id)

      first = ids(sitting(size: 4)) & twins

      expect(first.size).to(eq(1))
      expect(ids(sitting(size: 4)) & twins).to(eq(first))
    end

    it "still serves a grammar point that shares its text with a word the learner knows" do
      known(word("比較", 1), "recognition")
      point = create(
        :lexeme,
        kind: :grammar,
        text: "比較",
        data: {"tbcl_grade" => 1, "grammar_slug" => "bijiao", "facets" => ["recognition"]}
      )

      expect(ids(sitting(size: 4))).to(include(point.id))
    end
  end

  describe "everyday Taiwan words" do
    def everyday(text, level = nil)
      create(
        :lexeme,
        kind: :word,
        text:,
        data: {"taiwan_only" => true, "tier" => 1,
               "tocfl_level" => (SentenceProfile::TOCFL_LEVELS[level - 1] if level)}.compact
      )
    end

    def picked = picker.send(:everyday_fresh_ids, 10, [])

    let!(:basic) { everyday("機車", 1) }
    let!(:advanced) { everyday("捷運", 4) }
    let!(:unleveled) { everyday("夜市") }

    it "offers a beginner only the leveled words within reach" do
      expect(picked).to(eq([basic.id]))
    end

    it "adds the unleveled words once the learner has a level, still up to the ceiling" do
      user.update!(level: "1")

      expect(picked).to(contain_exactly(basic.id, unleveled.id))

      user.update!(level: "3")

      expect(picked).to(contain_exactly(basic.id, advanced.id, unleveled.id))
    end
  end

  describe "rows that can no longer be dealt" do
    it "drops a stale listening row so that production can open" do
      quiet = known(word("安靜"), "recognition", "reading")
      start(quiet, "listening", "production")

      expect(sitting).to(be_empty)
      expect(LexemeMemory.owned_by(user).where(lexeme: quiet).pluck(:facet)).not_to(include("listening"))
      expect(sitting).to(eq([token(quiet, "production")]))
    end

    it "does not let due rows that cannot be dealt take the places of real due cards, and keeps them" do
      mute = Array.new(10) { |index| known(word("啞#{index}"), "recognition", "reading") }
      mute.each do |lexeme|
        remember(lexeme, "listening", due_at: now - 1.hour, stability: 30.0, last_reviewed_at: now - 20.days)
      end

      real = Array.new(5) do |index|
        remember(
          word("真#{index}"),
          "recognition",
          due_at: now - 9.days,
          stability: 3.0,
          last_reviewed_at: now - 12.days
        )
      end

      expect(sitting(size: 5)).to(match_array(real.map { |memory| token(memory.lexeme, "recognition") }))
      expect(LexemeMemory.owned_by(user).where(facet: :listening, state: :review).count).to(eq(10))
    end

    it "never drops an unseen row that can still be dealt" do
      deepening_words(3)
      start(word("開始", 800), "reading")
      new_words(2)
      kept = LexemeMemory.owned_by(user).where(state: :unseen).ids

      sitting(size: 1)

      expect(LexemeMemory.where(id: kept).count).to(eq(kept.size))
    end
  end

  describe "a word studied in fewer facets" do
    it "gets its missing facets as unseen rows when it falls due, without dealing them yet" do
      solo = word("獨")
      remember(solo, "recognition", due_at: now - 1.hour)

      expect(sitting).to(eq([token(solo, "recognition")]))
      expect(LexemeMemory.active.owned_by(user).where(lexeme: solo, state: :unseen).pluck(:facet))
        .to(match_array(%w[production reading]))
    end

    it "is left alone by a single desk" do
      solo = word("獨")
      remember(solo, "recognition", due_at: now - 1.hour)
      desk = Collection.create!(kind: :manual, name: "Desk", user:, settings: {"facets" => %w[recognition]})
      desk.add_lexemes([solo.id])

      sitting("desk", collection: desk)

      expect(LexemeMemory.owned_by(user).where(lexeme: solo).count).to(eq(1))
    end
  end
end

RSpec.describe Study::Ordering do
  def card(lexeme_id, facet, difficulty: [1, 1, lexeme_id, 1])
    Study::Ordering::Card.new(lexeme_id:, facet:, difficulty:, familiarity: nil, derived: false)
  end

  it "seats the words in the given sequence and the rest by difficulty after them" do
    cards = [card(1, "recognition"), card(2, "recognition"), card(3, "recognition"), card(4, "recognition")]

    order = described_class.new.call(cards, sequence: [3, 1])

    expect(order.map(&:lexeme_id)).to(eq([3, 1, 2, 4]))
  end
end
