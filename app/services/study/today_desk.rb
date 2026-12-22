# frozen_string_literal: true

module Study
  class TodayDesk
    OVERLOAD = 150

    def initialize(user, now: Time.current)
      @user = user
      @now = now
    end

    def summary
      {due: due_count, new: Study::DailyLoad.new(@user, now: @now).remaining, overloaded: due_count > OVERLOAD}
    end

    def own_due_count = due_scope.where.not(Arel.sql(Placement::Seeder::UNTOUCHED_SQL)).count

    private

    def facet_ints
      Study::CardSet::SWIPE_FACETS.map { |facet| LexemeMemory.facets[facet] }
    end

    def due_count
      @due_count ||= due_scope.count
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
