# frozen_string_literal: true

module Admin
  class LessonFeedback
    REPORTS = 50

    Row = Data.define(:lesson, :slug, :counts) do
      def total = counts.values.sum
    end

    def rows
      tallies = CourseFeedback.where.not(rating: nil).group(:slug, :rating).count
      tallies
        .group_by { |(slug, _), _| slug }
        .map do |slug, pairs|
          counts = CourseFeedback.ratings.keys.index_with(0).merge(pairs.to_h { |(_, rating), count| [rating, count] })
          Row.new(lesson: Huayu::CourseLessons.find(slug), slug:, counts:)
        end
        .sort_by { |row| [-row.counts["unclear"], -row.counts["partly"], row.lesson&.number.to_i] }
    end

    def reports
      CourseFeedback.where.not(report: nil).includes(:user).order(updated_at: :desc).limit(REPORTS).map do |feedback|
        [feedback, Huayu::CourseLessons.find(feedback.slug)]
      end
    end

    def any? = CourseFeedback.exists?
  end
end
