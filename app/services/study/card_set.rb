# frozen_string_literal: true

module Study
  class CardSet
    BEYOND_REVIEWS = "reviews"
    BEYOND_ALL = "all"
    SWIPE_FACETS = %w[recognition production reading listening].freeze
    OPT_IN_FACETS = %w[tone writing].freeze
    AFTER_READING = %w[listening production].freeze
    SESSION_FACETS = (SWIPE_FACETS + OPT_IN_FACETS).freeze
    SITTING_CAP = 250
    SITTING_MODES = %w[daily today decks desk].freeze
    LADDER_MODES = %w[daily today decks].freeze
    SITTING_SIZES = Study::Preferences::RANGES.fetch("session_size")
    FRESH_RESERVE = 0.1
    DECK_SLICE = 200
    DUE_OVERFETCH = 3
    EVERYDAY_SHARE = 0.25
    GRAMMAR_SHARE = 0.15
    SENTENCE_SHARE = 0.15
    PRODUCTION_STABILITY_DAYS = 5.0
    PRODUCTION_AT_ONCE_DAYS = 14.0
    RECOMMENDED_MODES = %w[daily today].freeze
    DECK_MODES = %w[desk collection redo cram].freeze
    LEAST_OVERDUE_FIRST = <<~SQL
      CASE WHEN #{Placement::Seeder::UNTOUCHED_SQL} THEN 1 ELSE 0 END,
      CASE WHEN lexeme_memories.stability > 0 AND lexeme_memories.last_reviewed_at IS NOT NULL
      THEN EXTRACT(EPOCH FROM (CAST(:now AS timestamp) - lexeme_memories.last_reviewed_at)) / lexeme_memories.stability
      END ASC NULLS LAST, lexeme_memories.due_at, lexeme_memories.lexeme_id, lexeme_memories.facet
    SQL
      .squish
    CURRICULUM_SQL = "#{Lexeme::LEVEL_INDEX_SQL} NULLS LAST, #{Lexeme::FREQ_RANK_SQL} NULLS LAST, " \
      "#{Lexeme::MOE_INDEX_SQL} NULLS LAST".freeze
    STUDIED_SQL = <<~SQL
      EXISTS (
        SELECT 1 FROM lexeme_memories studied
        WHERE studied.lexeme_id = %s AND studied.user_id = :user_id AND studied.state <> :unseen
      )
    SQL
      .squish
    ANSWERED_SQL = <<~SQL
      EXISTS (
        SELECT 1 FROM lexeme_reviews answered
        WHERE answered.lexeme_id = lexeme_memories.lexeme_id AND answered.user_id = :user_id
      )
    SQL
      .squish
    MEANING_KNOWN_SQL = <<~SQL
      (
        lexeme_memories.facet = :reading AND EXISTS (
          SELECT 1 FROM lexeme_memories meant
          WHERE meant.lexeme_id = lexeme_memories.lexeme_id AND meant.user_id = lexeme_memories.user_id
          AND meant.facet = :recognition AND meant.state = :review
        )
      )
    SQL
      .squish
    PLACED_LAST_SQL = <<~SQL
      lexeme_memories.facet <> :reading AND lexeme_memories.lexeme_id NOT IN (
        SELECT opened.lexeme_id FROM lexeme_reviews opened
        WHERE opened.user_id = :user_id AND opened.state_before = :unseen
      )
    SQL
      .squish
    TWIN_SQL = <<~SQL
      NOT EXISTS (
        SELECT 1 FROM lexeme_memories twin_rows
        JOIN lexemes twins ON twins.id = twin_rows.lexeme_id
        WHERE twin_rows.user_id = :user_id AND twins.text = lexemes.text AND twins.id <> lexemes.id
        AND lexemes.kind <> :grammar AND twins.kind <> :grammar
      )
    SQL
      .squish
    EARLIER_SETTLED_SQL = <<~SQL
      NOT EXISTS (
        SELECT 1 FROM lexeme_memories earlier
        WHERE earlier.lexeme_id = lexeme_memories.lexeme_id AND earlier.user_id = lexeme_memories.user_id
        AND array_position(ARRAY[:ladder]::integer[], earlier.facet)
          < array_position(ARRAY[:ladder]::integer[], lexeme_memories.facet)
        AND NOT (lexeme_memories.facet IN (:opt_in) AND earlier.facet IN (:skipped))
        AND (
          earlier.activated_at IS NULL OR earlier.state <> :review
          OR (
            lexeme_memories.facet = :production
            AND (
              COALESCE(earlier.stability, 0) < :threshold
              OR (earlier.stability < :at_once AND earlier.last_reviewed_at >= :today)
            )
          )
        )
      )
    SQL
      .squish

    def initialize(user: Current.user, now: Time.current, settings: Study::Preferences.for(user))
      @user = user
      @now = now
      @settings = settings
      @facets = SWIPE_FACETS
      @derive = true
      @deck = nil
    end

    attr_reader :facets, :deck

    def sitting(mode:, size: nil, collection: nil, random: Random.new, beyond_limit: nil)
      prepare(mode, collection)
      @members = collection ? collection.study_units.ids : [] if mode == "desk"
      @beyond_limit = beyond_limit
      size = sitting_size(mode, size)
      due = due_cards(size)
      fresh = fresh_cards(size - [due.size, size - reserve(size)].min)
      due = due.first(size - fresh.size)
      heal(due)

      Ordering.new.call(due + fresh, sequence: sequence(due, fresh, random)).map(&:token)
    end

    def select(mode:, size: nil, collection: nil, offset: 0)
      prepare(mode, collection)
      ids = case mode
      when "cram"
        cram_ids(size, collection)
      when "collection", "redo"
        window_ids(collection, offset)
      when "mistakes"
        mistake_ids
      else
        []
      end

      activate_cards(deal(ids))
      ids
    end

    def tokens(lexeme_ids, facets: @facets, derive: @derive)
      Ordering.new.call(deal(lexeme_ids, facets, derive:)).map(&:token)
    end

    private

    def prepare(mode, collection)
      @mode = mode
      @deck = (collection if DECK_MODES.include?(mode) && collection&.desk?)
      @facets = facets_of(mode)
      @derive = @deck.nil?
      @recommended = RECOMMENDED_MODES.include?(mode)
      Study::Upkeep.new(@user, now: @now).refresh if @recommended && @user.is_a?(User)
    end

    def facets_of(mode)
      return @deck.study_settings.effective_facets if @deck

      LADDER_MODES.include?(mode) ? @settings.daily_facets : SWIPE_FACETS
    end

    def deal(lexeme_ids, facets = @facets, derive: @derive)
      Deal.new(user: @user, facets:, derive:).call(lexeme_ids)
    end

    def facet_ints
      @facets.map { |facet| LexemeMemory.facets[facet] }
    end

    def horizon
      @now + (@settings.learn_ahead_minutes * 60)
    end

    def sitting_size(mode, size)
      size = nil unless mode == "daily"
      (size.presence || @settings.session_size).to_i.clamp(SITTING_SIZES)
    end

    def reserve(size)
      [(size * FRESH_RESERVE).ceil, size - 1].min
    end

    def due_cards(limit)
      scope = LexemeMemory
        .active
        .owned_by(@user)
        .where(facet: facet_ints)
        .where
        .not(state: :unseen)
        .where(due_at: ..horizon)
      scope = scope.where(lexeme_id: @members) if @mode == "desk"
      scope = scope.where.not(state: :review) if review_allowance.zero?
      reviews = Set.new
      pairs = scope
        .order(Arel.sql(LEAST_OVERDUE_FIRST, now: @now))
        .limit(limit * DUE_OVERFETCH)
        .pluck(:lexeme_id, :facet, :state)
        .map { |lexeme_id, facet, state|
          reviews << [lexeme_id, facet] if state == "review"
          [lexeme_id, facet]
        }
      within_allowance(cards_for(pairs), reviews).first(limit)
    end

    def within_allowance(cards, reviews)
      left = review_allowance
      cards.select { |card| reviews.exclude?([card.lexeme_id, card.facet]) || (left -= 1) >= 0 }
    end

    def review_allowance
      return Float::INFINITY if !limited? || @beyond_limit == BEYOND_REVIEWS

      daily_load.reviews_left
    end

    def cards_for(pairs)
      rank = pairs.each_with_index.to_h

      deal(pairs.map(&:first), derive: false)
        .select { |card| rank.key?([card.lexeme_id, card.facet]) }
        .sort_by { |card| rank.fetch([card.lexeme_id, card.facet]) }
    end

    def heal(due)
      return if due.empty? || !ladder?

      activate_cards(deal(due.map(&:lexeme_id), derive: false).select(&:fresh?))
    end

    def ladder? = LADDER_MODES.include?(@mode)

    def fresh_cards(budget)
      return [] if budget <= 0
      return desk_fresh_cards(budget) unless ladder?

      deepening = review_allowance.zero? ? [] : deepening_cards(budget)
      room = [budget - [deepening.size, (budget / 2.0).ceil].min, allowance].min
      fresh = new_item_cards(room)
      deepening.first(budget - fresh.size) + fresh
    end

    def allowance
      return Float::INFINITY unless limited?

      daily_load.remaining
    end

    def limited? = @beyond_limit != BEYOND_ALL && @recommended && @user.is_a?(User)

    def daily_load = @daily_load ||= Study::DailyLoad.new(@user, now: @now, preferences: @settings)

    def ladder_ints
      (Ordering::FACET_ORDER & @facets).map { |facet| LexemeMemory.facets.fetch(facet) }
    end

    def deepening_cards(limit)
      ladder = ladder_ints
      scope = LexemeMemory
        .active
        .owned_by(@user)
        .joins(:lexeme)
        .where(facet: ladder, state: LexemeMemory.states[:unseen])
        .where(
          "#{ANSWERED_SQL} OR #{MEANING_KNOWN_SQL}",
          user_id: @user&.id,
          reading: LexemeMemory.facets[:reading],
          recognition: LexemeMemory.facets[:recognition],
          review: LexemeMemory.states[:review]
        )
        .where(
          EARLIER_SETTLED_SQL,
          ladder:,
          opt_in: LexemeMemory.facets.values_at(*OPT_IN_FACETS),
          skipped: LexemeMemory.facets.values_at(*AFTER_READING),
          review: LexemeMemory.states[:review],
          production: LexemeMemory.facets[:production],
          threshold: PRODUCTION_STABILITY_DAYS,
          at_once: PRODUCTION_AT_ONCE_DAYS,
          today: @now.in_time_zone.beginning_of_day
        )
      scope = scope.where(lexeme_id: own_deck_items.select(:lexeme_id)) if @mode == "decks"
      order = Arel.sql(
        "#{PLACED_LAST_SQL}, #{CURRICULUM_SQL}, lexeme_memories.lexeme_id, " \
          "array_position(ARRAY[:ladder]::integer[], lexeme_memories.facet)",
        user_id: @user&.id,
        reading: LexemeMemory.facets[:reading],
        unseen: LexemeMemory.states[:unseen],
        ladder:
      )
      pairs = scope.order(order).limit(limit).pluck(:lexeme_id, :facet)
      cards = cards_for(pairs)
      stale = pairs - cards.map { |card| [card.lexeme_id, card.facet] }
      unseen_rows.where(%i[lexeme_id facet] => stale).delete_all if stale.any?
      cards
    end

    def unseen_rows
      LexemeMemory.owned_by(@user).where(state: LexemeMemory.states[:unseen], facet: facet_ints)
    end

    def new_item_cards(room)
      return [] if room <= 0

      ids = new_item_ids(room)
      return [] if ids.empty?

      cards = deal(ids, derive: @mode != "decks")
      texts = unmet_texts(cards.map(&:lexeme_id).uniq)
      glyphs = Set.new
      firsts = cards.group_by(&:lexeme_id).filter_map do |lexeme_id, pile|
        first = pile.min_by(&:facet_rank)
        first if first.fresh? && texts.key?(lexeme_id) && glyphs.add?(texts[lexeme_id])
      end

      taken = whole_groups(in_groups(firsts, ids), room)
      chosen = taken.to_set(&:lexeme_id)
      activate_cards(cards.select { |card| card.fresh? && chosen.include?(card.lexeme_id) })
      taken
    end

    def in_groups(cards, ids)
      seat = ids.each_with_index.to_h
      parent_seat = LexemeLink
        .where(parent_id: ids, child_id: cards.select(&:derived).map(&:lexeme_id))
        .pluck(:child_id, :parent_id)
        .each_with_object({}) { |(child, parent), acc| acc[child] = [acc[child], seat[parent]].compact.min }

      cards
        .group_by do |card|
          next [seat[card.lexeme_id], 0] unless card.derived

          parent_seat.key?(card.lexeme_id) ? [parent_seat[card.lexeme_id], 0] : [ids.size, card.lexeme_id]
        end
        .sort_by(&:first)
        .map { |_seat, group| group.sort_by { |card| [card.derived ? 0 : 1, card.lexeme_id] } }
    end

    def whole_groups(groups, room)
      groups.each_with_object([]) do |group, taken|
        left = room - taken.size
        break taken if left <= 0

        if group.size <= left
          taken.concat(group)
        elsif group.size > room
          word = group.reject(&:derived)
          taken.concat(word) if word.size <= left
        end
      end
    end

    def new_item_ids(room)
      return own_deck_fresh_ids(room, []) if @mode == "decks"
      return usual_ids(room, []) unless starter_underway?

      share(
        room,
        (room / 2.0).ceil,
        -> (count) { starter_word_ids(count) },
        -> (count, taken) { usual_ids(count, taken) }
      )
    end

    def share(count, lead_half, lead, rest)
      return [] if count <= 0

      led = lead.call(count)
      others = rest.call(count - [led.size, lead_half].min, led.first(lead_half))
      (led - others).first(count - others.size) + others
    end

    def usual_ids(room, except)
      ration = ration_ids(room)
      taken = lesson_word_ids(room - ration.size, except + ration) + ration
      taken + split_ids(room - taken.size, except + taken)
    end

    def starter_word_ids(count)
      word_ids(Huayu::StarterTrack.lessons.flat_map(&:words).map { |word| [:starter, word] }, count)
    end

    def lesson_word_ids(count, except)
      return [] unless @user.is_a?(User)

      words = CourseCompletion
        .owned_by(@user)
        .finished
        .order(completed_at: :desc, id: :desc)
        .pluck(:slug)
        .flat_map { |slug| lesson_words(slug) }
      word_ids(words, count, except)
    end

    def word_ids(words, count, except = [])
      return [] if count <= 0

      course = Huayu::CourseLessons.lexemes_for(
        words.filter_map { |kind, word| [word.zh, word.pos] if kind == :course },
        scope: Lexeme.visible_to(@user).select(:id, :text, :kind)
      )
      starter = Huayu::StarterTrack.lexemes_for(words.filter_map { |kind, word| word if kind == :starter })
      ids = words.filter_map { |kind, word| (kind == :course ? course[word.lexeme_key] : starter[word.zh])&.id }.uniq -
        except
      fresh = unmet_texts(ids)
      ids.select { |id| fresh.key?(id) }.first(count)
    end

    def lesson_words(slug)
      lesson = Huayu::CourseLessons.find(slug)
      return lesson.vocabulary.select(&:for_deck?).map { |word| [:course, word] } if lesson

      starter = slug.start_with?(Learn::Starter::PREFIX) &&
        Huayu::StarterTrack.find(slug.delete_prefix(Learn::Starter::PREFIX))
      starter ? starter.words.map { |word| [:starter, word] } : []
    end

    def studied_rows = LexemeMemory.owned_by(@user).where.not(state: :unseen)

    def unmet
      Lexeme
        .where
        .not(id: studied_rows.select(:lexeme_id))
        .where(TWIN_SQL, user_id: @user&.id, grammar: Lexeme.kinds.fetch("grammar"))
    end

    def starter_underway?
      return @starter_underway if defined?(@starter_underway)

      @starter_underway = @user.is_a?(User) && Learn::Starter.new(@user).underway?
    end

    def unmet_texts(ids)
      return {} if ids.empty?

      unmet.where(id: ids).pluck(:id, :text).to_h
    end

    def dealable(ids)
      found = unmet.where(id: ids).index_by(&:id)
      ids.select { |id| found.key?(id) && Lexemes::Facets.for(found[id]).intersect?(@facets) }
    end

    def split_ids(count, except)
      share(
        count,
        (count / 2.0).ceil,
        -> (wanted) { own_deck_fresh_ids(wanted, except) },
        -> (wanted, taken) { pool_side_ids(wanted, except + taken) }
      )
    end

    def pool_side_ids(count, except)
      share(
        count,
        count / 2,
        -> (wanted) { never_shown_ids(wanted, except) },
        -> (wanted, taken) { pool_ids(wanted, except + taken) }
      )
    end

    def never_shown_ids(count, except)
      ids = LexemeMemory
        .active
        .owned_by(@user)
        .where(facet: facet_ints, state: LexemeMemory.states[:unseen])
        .where
        .not(
          format(STUDIED_SQL, "lexeme_memories.lexeme_id"),
          user_id: @user&.id,
          unseen: LexemeMemory.states[:unseen]
        )
        .where
        .not(lexeme_id: except)
        .group(:lexeme_id)
        .order(Arel.sql("MAX(lexeme_memories.activated_at) DESC"), :lexeme_id)
        .limit(count * 4)
        .pluck(:lexeme_id)
      dealable(ids).first(count)
    end

    def pool_ids(count, except)
      return [] if count <= 0

      plan = @mode == "today" && StudyPlan.find_by(user: @user)
      return fresh_lexeme_ids(count, except) unless plan

      scoped = plan_scoped_fresh_ids(plan, count, except)
      scoped + (scoped.size < count ? fresh_lexeme_ids(count - scoped.size, except + scoped) : [])
    end

    def desk_fresh_cards(budget)
      cards = fresh_of(unseen_lexeme_ids(budget))
      if cards.size < budget
        cards = (cards + new_deck_cards(((budget - cards.size) / @facets.size.to_f).ceil)).uniq(&:token)
      end

      activate_cards(cards)
      cards.first(budget)
    end

    def fresh_of(lexeme_ids)
      return [] if lexeme_ids.empty?

      Ordering.new.easiest_first(deal(lexeme_ids).select(&:fresh?))
    end

    def new_deck_cards(count)
      covered = LexemeMemory.owned_by(@user).where(lexeme_id: @members, facet: facet_ints).group(:lexeme_id).count
      picked = []
      @members.reject { |id| covered.fetch(id, 0) >= @facets.size }.each_slice(DECK_SLICE) do |slice|
        hands = deal(slice).select(&:fresh?).group_by(&:lexeme_id)
        picked.concat(slice.filter_map { |id| hands[id] }.first(count - picked.size))
        break if picked.size >= count
      end

      Ordering.new.easiest_first(picked.flatten)
    end

    def own_deck_items
      CollectionItem.joins(:collection).merge(Collection.desks_for(@user))
    end

    def own_deck_fresh_ids(count, except)
      return [] if count <= 0

      ids = own_deck_items
        .where
        .not(
          format(STUDIED_SQL, "collection_items.lexeme_id"),
          user_id: @user&.id,
          unseen: LexemeMemory.states[:unseen]
        )
        .where
        .not(lexeme_id: except)
        .order(
          Arel.sql("collections.last_used_at DESC NULLS LAST"),
          "collections.position",
          "collection_items.position"
        )
        .pluck(:lexeme_id)
        .uniq
      ids.each_slice(DECK_SLICE).with_object([]) do |slice, taken|
        taken.concat(dealable(slice).first(count - taken.size))
        break taken if taken.size >= count
      end
    end

    def unseen_lexeme_ids(limit)
      LexemeMemory
        .active
        .owned_by(@user)
        .joins(:lexeme)
        .where(facet: facet_ints, state: LexemeMemory.states[:unseen], lexeme_id: @members)
        .order(Arel.sql(CURRICULUM_SQL), :lexeme_id)
        .limit(limit)
        .pluck(:lexeme_id)
        .uniq
    end

    def sequence(due, fresh, random)
      due_ids = due.map(&:lexeme_id).uniq.shuffle(random:)
      fresh_ids = Ordering.new.easiest_first(fresh).map(&:lexeme_id).uniq - due_ids
      seats = due_ids.each_with_index.map { |id, index| [(index + 1).fdiv(due_ids.size + 1), 0, id] } +
        fresh_ids.each_with_index.map { |id, index| [(index + 1).fdiv(fresh_ids.size + 1), 1, id] }

      seats.sort_by { |place, kind, _| [place, kind] }.map(&:last)
    end

    def window_ids(collection, offset = 0)
      return [] unless collection

      ids = collection.study_units.window(offset:, limit: SITTING_CAP)
      activate(ids)
      ids
    end

    def mistake_ids
      MistakeBook.new(@user, now: @now).lexeme_ids
    end

    def cram_ids(size, collection)
      size = (size.presence || @settings.session_size).to_i
      pool = collection ? collection.study_units.ids : frequency_pool_ids(size * 4)
      fresh = (pool - activated_lexeme_ids).first(size)
      activate(fresh)
      fresh
    end

    def ration_ids(room)
      return [] if room <= 0

      grammar = starter_underway? ? [] : grammar_fresh_ids((room * GRAMMAR_SHARE).round.clamp(0, room))
      grammar + sentence_fresh_ids((room * SENTENCE_SHARE).round.clamp(0, room - grammar.size))
    end

    def fresh_lexeme_ids(count, except)
      everyday = everyday_fresh_ids((count * EVERYDAY_SHARE).round, except)
      remaining = count - everyday.size
      return everyday if remaining <= 0

      everyday + frequency_pool_ids(remaining, unmet.where.not(id: except + everyday))
    end

    def grammar_fresh_ids(count)
      return [] if count <= 0

      scope = unmet.where(kind: :grammar)
      ceiling = level_ceiling
      scope = scope.up_to_level(ceiling) if ceiling
      next_level_first(scope).curriculum_order.limit(count).pluck(:id)
    end

    def sentence_fresh_ids(count)
      return [] if count <= 0

      scope = unmet
        .where(id: readable_sentences.select(:sentence_id))
        .left_joins(:sentence_profile)
        .where("lexemes.meanings ? :locale", locale: Locales.key)
      ceiling = level_ceiling
      scope = scope.where("#{SentenceProfile::LEVEL_SQL} <= ?", ceiling) if ceiling
      scope
        .order(Arel.sql("#{SentenceProfile::LEVEL_SQL} NULLS LAST"), :id)
        .limit(count * 4)
        .select(:id, :kind, :text, :data)
        .select { |sentence| Lexemes::Facets.for(sentence).intersect?(@facets) }
        .first(count)
        .map(&:id)
    end

    def readable_sentences
      known = LexemeMemory.owned_by(@user).state_review.select(:lexeme_id)
      SentenceWord
        .where(lexeme_id: known, sentence_id: Lexeme.voiced_sentences.select(:id))
        .group(:sentence_id)
        .having(
          "COUNT(*) = (SELECT COUNT(*) FROM sentence_words words WHERE words.sentence_id = sentence_words.sentence_id)"
        )
    end

    def everyday_fresh_ids(count, except)
      return [] if count <= 0

      scope = unmet
        .unrestricted
        .unprompted
        .where("lexemes.data->>'taiwan_only' = 'true' AND lexemes.data->>'tier' = '1'")
        .where
        .not(id: except)
      ceiling = level_ceiling
      if ceiling
        scope = scope.where(level_index: @user.level_grade.positive? ? [..ceiling, nil] : ..ceiling)
      end

      scope.order(Arel.sql("#{Lexeme::FREQ_RANK_SQL} NULLS LAST"), :id).limit(count).pluck(:id)
    end

    def plan_scoped_fresh_ids(plan, count, except)
      scope_ids = Study::PlanCalculator.new(plan).scope_lexeme_ids
      next_level_first(unmet.unprompted.taiwan_preferred.where(id: scope_ids).where.not(id: except))
        .curriculum_order
        .limit(count)
        .pluck(:id)
    end

    def frequency_pool_ids(limit, base = Lexeme.all)
      base = base.unprompted.taiwan_preferred
      scope = base.where(kind: %i[character word])
      ceiling = level_ceiling
      scope = scope.up_to_level(ceiling) if ceiling
      ids = next_level_first(scope).curriculum_order.limit(limit).pluck(:id)
      return ids if ids.size >= limit || ceiling.nil?

      ids +
        base
          .where(kind: %i[character word])
          .where
          .not(id: ids)
          .curriculum_order
          .limit(limit - ids.size)
          .pluck(:id)
    end

    def level_ceiling
      return nil unless @user.respond_to?(:level_grade)

      @user.level_grade + 1
    end

    def next_level_first(scope)
      grade = level_ceiling.to_i - 1
      return scope unless grade.positive?

      scope.order(Arel.sql(Lexeme.sanitize_sql_array(["COALESCE(#{Lexeme::LEVEL_INDEX_SQL} <= ?, FALSE)", grade])))
    end

    def activated_lexeme_ids
      @activated_lexeme_ids ||= LexemeMemory.active.owned_by(@user).distinct.pluck(:lexeme_id)
    end

    def activate(ids)
      return if ids.blank?

      Lexemes::Activator.new(user: @user, now: @now).call_many(Lexeme.where(id: ids).to_a)
    end

    def activate_cards(cards)
      return if cards.empty?

      Lexemes::Activator.new(user: @user, now: @now).activate_pairs(
        cards.map { |card| [card.lexeme_id, LexemeMemory.facets.fetch(card.facet)] }
      )
    end
  end
end
