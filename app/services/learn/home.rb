# frozen_string_literal: true

module Learn
  class Home
    RECENT_DECKS = 5
    ACTIVITY_WEEKS = 12

    attr_reader :user

    def initialize(user)
      @user = user
    end

    def layout = user.goal || (user.entry_door ? "classes" : "guided")

    def on_desk
      @on_desk ||= LexemeMemory.active.owned_by(user).joins(:lexeme).distinct.count(:lexeme_id)
    end

    def today = @today ||= Study::TodayDesk.new(user).summary

    def daily_load = @daily_load ||= Study::DailyLoad.new(user)

    def road = @road ||= Learn::Road.new(user)

    def plan = road.plan

    def target_level
      plan&.target_level || road.current&.level_tag || Learn::Road::LEVELS.first
    end

    def target_milestone
      road.milestones.find { |milestone| milestone.level_tag == target_level } || road.current
    end

    def grammar_level = Huayu::GrammarLessons.level_for(target_level)

    def decks = @decks ||= Collection.desks_for(user).recent.limit(RECENT_DECKS).to_a

    def decks_count = @decks_count ||= Collection.desks_for(user).count

    def course = @course ||= Huayu::CourseProgress.new(user)

    def beyond_course? = Huayu::CourseLessons.beyond?(user.level_grade)

    def resume = beyond_course? ? nil : course.resume

    def resume_lesson = resume&.lesson

    def resume_slice = resume_lesson && course.slice_for(resume_lesson.stage)

    def starter = @starter ||= Learn::Starter.new(user)

    def starter_first?
      starter.underway? &&
        !resume&.current? &&
        Huayu::CourseLessons.lessons.none? { |lesson| course.completions.key?(lesson.slug) }
    end

    def lesson_block? = starter_first? || resume_lesson.present?

    def placement
      return @placement if defined?(@placement)

      @placement = PlacementTest.where(user:).unfinished.order(:created_at, :id).last
    end

    def report = @report ||= StatsReport.new(user:)

    def streak = @streak ||= report.streak

    def activity = @activity ||= report.activity(weeks: ACTIVITY_WEEKS)
  end
end
