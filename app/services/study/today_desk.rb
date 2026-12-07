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

    private

    def facet_ints
      Study::CardSet::SWIPE_FACETS.map { |facet| LexemeMemory.facets[facet] }
    end

    def due_count
      @due_count ||= LexemeMemory
        .active
        .owned_by(@user)
        .where(facet: facet_ints)
        .where
        .not(state: :unseen)
        .where(due_at: ..@now)
        .count
    end
  end
end
