# frozen_string_literal: true

module Learn
  class FirstSteps
    STEPS = %i[setup begin return].freeze

    def initialize(user)
      @user = user
    end

    def current
      return :return if started?

      @user.setup_pending? ? :setup : :begin
    end

    def show? = current != :return

    def setup? = current == :setup

    def done?(step) = STEPS.index(step) < STEPS.index(current)

    private

    def started?
      return @started if defined?(@started)

      @started = User.where(id: @user.id).where(signs.map { |rows| rows.arel.exists }.reduce(:or)).exists?
    end

    def signs
      [
        LexemeMemory.active.owned_by(@user),
        CourseCompletion.owned_by(@user),
        Collection.desks_for(@user),
        StudyPlan.where(user: @user)
      ]
    end
  end
end
