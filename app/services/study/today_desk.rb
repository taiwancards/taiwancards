# frozen_string_literal: true

module Study
  class TodayDesk
    def initialize(user, now: Time.current, preferences: nil)
      @user = user
      @now = now
      @preferences = preferences || Study::Preferences.for(user)
    end

    def summary
      {
        due: due_today,
        waiting: counts[:all],
        limit: load.review_limit,
        new: load.remaining,
        overloaded: counts[:all] > load.review_limit
      }
    end

    def own_due_count = counts[:own]

    def load = @load ||= Study::DailyLoad.new(@user, now: @now, preferences: @preferences, desk: self)

    private

    def due_today = [counts[:all], counts[:steps] + load.reviews_left].min

    def counts
      @counts ||= %i[all steps own].zip(
        due_scope.pick(
          Arel.sql("COUNT(*)"),
          Arel.sql("COUNT(*) FILTER (WHERE lexeme_memories.state <> ?)", LexemeMemory.states.fetch("review")),
          Arel.sql("COUNT(*) FILTER (WHERE NOT (#{Placement::Seeder::UNTOUCHED_SQL}))")
        )
      ).to_h
    end

    def facet_ints
      @preferences.daily_facets.map { |facet| LexemeMemory.facets[facet] }
    end

    def due_scope
      LexemeMemory
        .active
        .owned_by(@user)
        .where(facet: facet_ints)
        .where
        .not(state: :unseen)
        .where(due_at: ..@now)
    end
  end
end
