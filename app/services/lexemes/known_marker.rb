# frozen_string_literal: true

module Lexemes
  class KnownMarker
    FACETS = %w[recognition reading].freeze
    BASE_STABILITY = 60.0
    DIFFICULTY = 4.0
    FIRST_DUE_DAY = 21
    MIN_WINDOW_DAYS = 45
    MAX_WINDOW_DAYS = 180
    REVIEWS_PER_DAY = 40

    def initialize(user, now: Time.current, rng: Random.new)
      @user = user
      @now = now
      @rng = rng
    end

    def call(lexemes)
      lexemes = Array(lexemes).uniq
      return {marked: 0, lexemes: 0} if lexemes.empty?

      window = window_days(lexemes.size)
      held = memories_of(lexemes)
      seeded = []
      postponed = []

      lexemes.each_with_index do |lexeme, index|
        due = @now + (FIRST_DUE_DAY + offset_for(index, lexemes.size, window)).days

        (FACETS & Lexemes::Facets.for(lexeme)).each do |facet|
          memory = held[[lexeme.id, facet]]
          key = {lexeme_id: lexeme.id, facet: LexemeMemory.facets.fetch(facet), user_id: @user.id}

          if fresh?(memory)
            seeded << key.merge(seed_attributes(due))
          elsif memory.due_at.nil? || memory.due_at < due
            postponed << key.merge(due_at: due, **lasting(memory))
          end
        end
      end

      LexemeMemory.transaction { [seeded, postponed].each { |rows| write(rows) } }

      {marked: seeded.size + postponed.size, lexemes: lexemes.size}
    end

    def keep_normal(lexemes)
      lexemes = Array(lexemes)
      Lexemes::Activator.new(user: @user, now: @now).call_many(lexemes)

      {kept: lexemes.size}
    end

    private

    def memories_of(lexemes)
      LexemeMemory
        .where(user: @user, lexeme_id: lexemes.map(&:id), facet: FACETS)
        .index_by { |memory| [memory.lexeme_id, memory.facet] }
    end

    def lasting(memory)
      settled = memory.stability.to_f >= BASE_STABILITY
      return memory.slice(:stability, :slow_stability, :fast_stability).symbolize_keys if settled

      {stability: BASE_STABILITY, slow_stability: nil, fast_stability: nil}
    end

    def write(rows)
      return if rows.empty?

      LexemeMemory.upsert_all(rows, unique_by: %i[lexeme_id facet user_id])
    end

    def fresh?(memory)
      memory.nil? || (memory.state_unseen? && memory.reps.to_i.zero?)
    end

    def window_days(total)
      (total / REVIEWS_PER_DAY.to_f).ceil.clamp(MIN_WINDOW_DAYS, MAX_WINDOW_DAYS)
    end

    def offset_for(index, total, window)
      total.zero? ? 0 : (index.to_f / total * window)
    end

    def seed_attributes(due)
      {
        state: LexemeMemory.states.fetch("review"),
        stability: BASE_STABILITY * @rng.rand(0.85..1.15),
        difficulty: DIFFICULTY,
        reps: 1,
        lapses: 0,
        step: 0,
        activated_at: @now,
        last_reviewed_at: @now,
        due_at: due
      }
    end
  end
end
