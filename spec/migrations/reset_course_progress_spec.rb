# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261130120000_reset_course_progress")

RSpec.describe ResetCourseProgress do
  it "deletes the course lessons, the stage tests and the whole pre-course and keeps the TOCFL papers" do
    user = create(:user)
    %w[
      hello
      where-from
      exam:novice1
      exam:a2
      starter:hello
      starter:time
      tocfl:novice-reading-1
    ].each do |slug|
      CourseCompletion.create!(user:, slug:, score: 1, total: 2, completed_at: Time.current)
    end

    ActiveRecord::Migration.suppress_messages { described_class.new.migrate(:up) }

    expect(CourseCompletion.pluck(:slug)).to(contain_exactly("tocfl:novice-reading-1"))
  end
end
