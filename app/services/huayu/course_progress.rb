# frozen_string_literal: true

module Huayu
  class CourseProgress
    BANDS = {
      "novice1" => "TOCFL Novice 1",
      "novice2" => "TOCFL Novice 2",
      "a1" => "TOCFL Band A · A1",
      "a2" => "TOCFL Band A · A2",
      "b1" => "TOCFL Band B · B1"
    }.freeze

    WORDS = ProcessCache.new(ttl: 600, limit: BANDS.size)

    Resume = Data.define(:lesson, :current, :tab, :left) do
      def current? = current
    end

    Slice = Data.define(
      :stage,
      :lessons,
      :done,
      :words_met,
      :words_total,
      :grammar_met,
      :grammar_total,
      :exercises_score,
      :exercises_total,
      :last_finished_at
    ) do
      def percent = share(done, lessons)

      def words_percent = share(words_met, words_total)

      def grammar_percent = share(grammar_met, grammar_total)

      def lesson_share = lessons.zero? ? 0.0 : (100.0 / lessons)

      def finished? = lessons.positive? && done == lessons

      def started? = done.positive?

      private

      def share(part, whole)
        return 0 if whole.to_i.zero?

        ((part.to_f / whole) * 100).round
      end
    end

    def self.band_words(stage)
      name = BANDS[stage]
      return Set.new if name.nil?

      WORDS.fetch(stage) do
        collection = Collection.find_by(name: name)
        collection ? collection.lexemes.pluck(:text).to_set : Set.new
      end
    end

    def self.forget_words! = WORDS.clear

    def initialize(user)
      @user = user
    end

    def slices
      @slices ||= CourseLessons.stages.map { |stage| slice(stage) }
    end

    def slice_for(stage_slug)
      slices.find { |slice| slice.stage.slug == stage_slug }
    end

    def overall
      done = slices.sum(&:done)
      lessons = slices.sum(&:lessons)
      lessons.zero? ? 0 : ((done.to_f / lessons) * 100).round
    end

    def resume
      return @resume if defined?(@resume)

      @resume = current_resume || first_open
    end

    def completions
      @completions ||= rows.select(&:finished?).index_by(&:slug)
    end

    def lesson_finished? = CourseLessons.lessons.any? { |lesson| completions.key?(lesson.slug) }

    def started
      @started ||= rows.reject(&:finished?).index_by(&:slug)
    end

    def pace
      finished = completions.values.select(&:completed_at)
      return nil if finished.size < 2

      first = finished.map(&:completed_at).min
      last = finished.map(&:completed_at).max
      days = ((last - first) / 1.day).round.clamp(1, 3650)
      Pace.new(lessons: finished.size, days: days, first: first, last: last)
    end

    Pace = Data.define(:lessons, :days, :first, :last) do
      def per_week = ((lessons.to_f / days) * 7).round(1)

      def per_day = lessons.to_f / days

      def finish_by(remaining)
        return nil if remaining.zero? || per_day <= 0

        Date.current + (remaining / per_day).ceil
      end
    end

    private

    def rows = @rows ||= CourseCompletion.owned_by(@user).of_course.to_a

    def current_resume
      started.values.sort_by(&:updated_at).reverse_each do |row|
        lesson = CourseLessons.find(row.slug)
        next if lesson.nil?

        return Resume.new(
          lesson:,
          current: true,
          tab: row.tab.presence_in(CourseLessons::TABS),
          left: lesson.counted_keys.size - lesson.counted_answers(row.lesson_answers(lesson))
        )
      end

      nil
    end

    def first_open
      lesson = CourseLessons.lessons.find { |entry| !completions.key?(entry.slug) }
      lesson && Resume.new(lesson:, current: false, tab: nil, left: lesson.counted_keys.size)
    end

    def slice(stage)
      lessons = CourseLessons.by_stage[stage.slug].to_a
      finished = lessons.select { |lesson| completions.key?(lesson.slug) }
      band = self.class.band_words(stage.slug)
      level = GrammarLessons.level_for(stage.slug)

      Slice.new(
        stage: stage,
        lessons: lessons.size,
        done: finished.size,
        words_met: finished.flat_map(&:words).uniq.count { |word| band.include?(word) },
        words_total: band.size,
        grammar_met: finished.flat_map { |lesson| lesson.grammar.map(&:slug) }.uniq.size,
        grammar_total: GrammarLessons.taught.count { |lesson| lesson.level == level },
        exercises_score: finished.sum { |lesson| completions[lesson.slug].score.to_i },
        exercises_total: finished.sum { |lesson| completions[lesson.slug].total.to_i },
        last_finished_at: finished.filter_map { |lesson| completions[lesson.slug].completed_at }.max
      )
    end
  end
end
