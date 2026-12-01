# frozen_string_literal: true

require "rails_helper"

RSpec.describe Scans::Allowance do
  def fill(person, count)
    count.times do
      Scan.create!(user: person, day: Scan.learner_day(person), bytes: 1, width: 1, height: 1, state: :done)
    end
  end

  it "counts down a learner's day and runs out at the daily limit" do
    learner = create(:user)
    fill(learner, 3)

    allowance = described_class.new(learner)
    expect(allowance).to(be_limited)
    expect(allowance.to_h).to(eq(remaining: 7, remaining_label: I18n.t("scan.remaining", count: 7, daily: Scan::DAILY)))

    fill(learner, 7)
    expect(described_class.new(learner)).to(be_none_left.and(be_exhausted))
  end

  it "leaves the admin unlimited, with no count to show" do
    admin = create(:user, :admin)
    fill(admin, Scan::DAILY)

    allowance = described_class.new(admin)
    expect(allowance).not_to(be_limited)
    expect(allowance).not_to(be_none_left)
    expect(allowance).not_to(be_exhausted)
    expect(allowance.remaining).to(be_nil)
    expect(allowance.label).to(be_nil)
    expect(allowance.to_h).to(eq({}))
  end
end
