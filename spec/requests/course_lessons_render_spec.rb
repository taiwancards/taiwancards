# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Every course lesson", :no_auth do
  before { Huayu::CourseLessons.reset! }

  it "renders each line of its text as a reading line, and each of its tasks" do
    lessons = Huayu::CourseLessons.lessons
    expect(lessons.size).to(be >= 137)

    lessons.each do |lesson|
      get("/en/course/#{lesson.slug}")

      expect(response).to(have_http_status(:ok), lesson.slug)
      page = Nokogiri::HTML(response.body)
      lines = page.css("[data-controller~='reading'] .reading-line")
      expect(lines.size).to(eq(lesson.parts.count { |part| part.zh.present? }), lesson.slug)
      expect(page.css("[data-task-id]").map { |task| task["data-task-id"] }).to(eq(lesson.task_keys), lesson.slug)
      expect(page.at_css("[data-lesson-store]")["data-course-quiz-total-value"]).to(
        eq(lesson.counted_keys.size.to_s),
        lesson.slug
      )
    end
  end
end
