# frozen_string_literal: true

module Admin
  class CourseLog
    FEEDBACK_LIMIT = 50
    HARD_LIMIT = 20
    LEARNER_LIMIT = 100

    LessonRow = Data.define(:lesson, :opened, :finished, :score, :total, :views, :ratings) do
      def percent = CourseLog.percent(score, total)
    end

    LearnerRow = Data.define(:user, :finished, :started, :score, :total, :last_at) do
      def percent = CourseLog.percent(score, total)
    end

    HardTask = Data.define(:lesson, :task, :wrong, :answered) do
      def percent = CourseLog.percent(wrong, answered)
    end

    Visit = Data.define(:row, :lesson, :stage, :marks)

    def self.percent(part, whole) = whole.to_i.zero? ? nil : (part * 100.0 / whole).round

    def initialize(user: nil)
      @user = user
    end

    attr_reader :user

    def learner_count = rows.map(&:user_id).uniq.size

    def finished_count = rows.count(&:finished?)

    def started_count = rows.count { |row| !row.finished? }

    def feedback
      scope = CourseFeedback.includes(:user).order(updated_at: :desc).limit(FEEDBACK_LIMIT)
      scope = scope.where(user:) if user
      scope.map { |entry| [entry, Huayu::CourseLessons.find(entry.slug)] }
    end

    def learners
      people = User.where(id: by_user.keys).index_by(&:id)
      by_user
        .map { |id, own| learner_row(people.fetch(id), own) }
        .sort_by(&:last_at)
        .last(LEARNER_LIMIT)
        .reverse
    end

    def lessons
      by_slug = rows.group_by(&:slug)
      Huayu::CourseLessons.lessons.filter_map do |lesson|
        own = by_slug.fetch(lesson.slug, [])
        views = guest_views.fetch("/course/#{lesson.slug}", 0)
        next if own.empty? && views.zero? && !ratings.key?(lesson.slug)

        done = own.select(&:finished?)
        LessonRow.new(
          lesson:,
          opened: own.size,
          finished: done.size,
          score: done.sum(&:score),
          total: done.sum(&:total),
          views:,
          ratings: ratings.fetch(lesson.slug, {})
        )
      end
    end

    def hard_tasks
      rows
        .group_by(&:slug)
        .flat_map { |slug, own| failures(Huayu::CourseLessons.find(slug), own) }
        .sort_by { |task| [-task.wrong, -task.percent] }
        .first(HARD_LIMIT)
    end

    def visits
      rows.sort_by(&:updated_at).reverse.map do |row|
        lesson = Huayu::CourseLessons.find(row.slug)
        stage = Huayu::CourseLessons.stages.find { |entry| entry.exam_slug == row.slug } if lesson.nil?
        Visit.new(row:, lesson:, stage:, marks: marks(lesson, row))
      end
    end

    def events
      scope = ActivityEvent.since(ActivityEvent::RETENTION.ago).where(controller: "course", user_id: learner_scope)
      scope.recent.includes(:user)
    end

    private

    def rows = @rows ||= CourseCompletion.of_course.where(user_id: learner_scope).to_a

    def by_user = @by_user ||= rows.group_by(&:user_id)

    def learner_scope = user ? user.id : User.where(admin: false).select(:id)

    def learner_row(person, own)
      done = own.select(&:finished?)
      LearnerRow.new(
        user: person,
        finished: done.size,
        started: own.size - done.size,
        score: done.sum(&:score),
        total: done.sum(&:total),
        last_at: own.map(&:updated_at).max
      )
    end

    def ratings
      @ratings ||= CourseFeedback
        .where
        .not(rating: nil)
        .group(:slug, :rating)
        .count
        .each_with_object({}) { |((slug, rating), count), found| (found[slug] ||= {})[rating] = count }
    end

    def guest_views
      @guest_views ||= PageView.where(signed_in: false).where("path LIKE '/course/%'").group(:path).sum(:views)
    end

    def failures(lesson, own)
      return [] if lesson.nil?

      answers = own.map { |row| row.lesson_answers(lesson) }
      lesson.tasks.uniq(&:key).filter_map do |task|
        verdicts = answers.map { |given| given[task.key] }.compact
        wrong = verdicts.count(false)
        HardTask.new(lesson:, task:, wrong:, answered: verdicts.size) if wrong.positive?
      end
    end

    def marks(lesson, row)
      return [] if lesson.nil?

      given = row.lesson_answers(lesson)
      lesson.tasks.uniq(&:key).filter_map { |task| [task, given[task.key]] if given.key?(task.key) }
    end
  end
end
