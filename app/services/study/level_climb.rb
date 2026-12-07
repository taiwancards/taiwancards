# frozen_string_literal: true

module Study
  class LevelClimb
    WINDOW = 10
    EASY_NEEDED = 8
    RECENT_DAYS = 30
    SKIP_HINT_GAP = 7.days
    EVIDENCE_KINDS = %i[word character].freeze
    TOP_GRADE = User::LEVELS.last.to_i

    def initialize(user, now: Time.current)
      @user = user
      @now = now
    end

    def call
      return unless @user.is_a?(User)

      grade = @user.level_grade
      return if grade >= TOP_GRADE || !at_ease?(grade)

      Learn::Starter.new(@user).underway? ? hint_skip : raise_level(grade)
    end

    private

    def raise_level(grade)
      @user.level = (grade + 1).to_s
      @user.save!
      :raised
    end

    def hint_skip
      shown = @user.skip_hint_at
      return if shown && shown > @now - SKIP_HINT_GAP

      @user.skip_hint_at = @now
      @user.save!
      :skip_hint
    end

    def at_ease?(grade)
      ratings = recent_firsts(grade).pluck(:rating)
      ratings.size == WINDOW && ratings.count(Fsrs::Scheduler::RATINGS[:easy]) >= EASY_NEEDED
    end

    def recent_firsts(grade)
      since = [@user.level_set_at, @now - RECENT_DAYS.days].compact.max
      LexemeReview
        .first_ever
        .where(user: @user, reviewed_at: since..)
        .joins(:lexeme)
        .where(lexemes: {kind: EVIDENCE_KINDS, level_index: (grade + 1)..})
        .order(reviewed_at: :desc, id: :desc)
        .limit(WINDOW)
    end
  end
end
