# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::Activation do
  let(:now) { Time.zone.local(2026, 11, 26, 15) }
  let(:stats) { described_class.new(now:) }

  def learner(on, hour: 10, **attributes)
    create(:user, created_at: Time.zone.local(on.year, on.month, on.day, hour), **attributes)
  end

  def review!(user, on:, count: 1, at: nil)
    lexeme = create(:lexeme, kind: :word, text: "詞#{SecureRandom.hex(3)}")
    memory = LexemeMemory.create!(user:, lexeme:, facet: :recognition, state: :review, due_at: 1.day.from_now)
    count.times do
      LexemeReview.create!(
        user:,
        lexeme:,
        lexeme_memory: memory,
        facet: :recognition,
        rating: 3,
        reviewed_at: at || on.in_time_zone.noon,
        reviewed_on: on
      )
    end
  end

  describe "#cohorts" do
    let(:rows) { stats.cohorts.index_by(&:week) }

    it "lists the last twelve signup weeks newest first, empty weeks included, then a total" do
      weeks = stats.cohorts.map(&:week)

      expect(weeks.size).to(eq(13))
      expect(weeks.first).to(eq(Date.new(2026, 11, 23)))
      expect(weeks[11]).to(eq(Date.new(2026, 9, 7)))
      expect(weeks.last).to(be_nil)
      expect(stats.cohorts.first.to_h).to(include(signups: 0, second_day_base: nil, week_later_base: nil))
    end

    it "counts every step of an old cohort against its signups" do
      keen = learner(Date.new(2026, 11, 2))
      review!(keen, on: Date.new(2026, 11, 2), count: 12)
      review!(keen, on: Date.new(2026, 11, 9))
      review!(learner(Date.new(2026, 11, 3)), on: Date.new(2026, 11, 3), count: 3)
      learner(Date.new(2026, 11, 4))

      expect(rows[Date.new(2026, 11, 2)].to_h).to(
        eq(
          week: Date.new(2026, 11, 2),
          signups: 3,
          rated: 2,
          ten: 1,
          second_day: 1,
          week_later: 1,
          second_day_base: 3,
          week_later_base: 3
        )
      )
    end

    it "does not call a return after a week one that came six days later" do
      early = learner(Date.new(2026, 11, 2))
      review!(early, on: Date.new(2026, 11, 2))
      review!(early, on: Date.new(2026, 11, 8))

      expect(rows[Date.new(2026, 11, 2)].to_h).to(include(second_day: 1, week_later: 0, week_later_base: 1))
    end

    it "takes the signup day in the learner's own time zone" do
      late = create(:user, time_zone: "America/Los_Angeles", created_at: Time.utc(2026, 11, 3, 4))
      review!(late, on: Date.new(2026, 11, 9))

      expect(rows[Date.new(2026, 11, 2)].week_later).to(eq(1))
    end

    it "withholds the week-later share while any member of the cohort is under seven days old" do
      old = learner(Date.new(2026, 11, 16))
      review!(old, on: Date.new(2026, 11, 23))
      fresh = learner(Date.new(2026, 11, 21))
      review!(fresh, on: Date.new(2026, 11, 21))
      review!(fresh, on: Date.new(2026, 11, 22))

      expect(rows[Date.new(2026, 11, 16)].to_h).to(
        include(signups: 2, rated: 2, second_day: 1, week_later: 1, second_day_base: 2, week_later_base: nil)
      )
    end

    it "withholds the another-day share for a cohort that started today" do
      review!(learner(now.to_date), on: now.to_date)

      expect(rows[Date.new(2026, 11, 23)].to_h).to(
        include(signups: 1, rated: 1, second_day_base: nil, week_later_base: nil)
      )
    end

    it "opens the another-day share once one member has had a second day" do
      learner(now.to_date - 1)
      learner(now.to_date)

      expect(rows[Date.new(2026, 11, 23)].second_day_base).to(eq(2))
    end

    it "leaves admins and accounts older than the window out" do
      review!(create(:user, :admin, created_at: Time.zone.local(2026, 11, 3, 10)), on: Date.new(2026, 11, 3))
      learner(Date.new(2026, 9, 6))

      expect(stats.cohorts.sum { |row| row.week ? row.signups : 0 }).to(eq(0))
      expect(stats.cohorts.last.signups).to(eq(0))
    end

    it "totals only the cohorts old enough for each column" do
      keen = learner(Date.new(2026, 11, 2))
      review!(keen, on: Date.new(2026, 11, 2), count: 10)
      review!(keen, on: Date.new(2026, 11, 12))
      fresh = learner(Date.new(2026, 11, 21))
      review!(fresh, on: Date.new(2026, 11, 21))
      review!(fresh, on: Date.new(2026, 11, 22))
      review!(learner(now.to_date), on: now.to_date)

      expect(stats.cohorts.last.to_h).to(
        eq(
          week: nil,
          signups: 3,
          rated: 3,
          ten: 1,
          second_day: 2,
          week_later: 1,
          second_day_base: 2,
          week_later_base: 1
        )
      )
    end
  end

  describe "#reminders" do
    def deliver!(user, trigger:, sent_at:, clicked_at: nil, error: nil)
      ReminderDelivery.create!(
        user:,
        trigger:,
        path: "/desk",
        locale: "en",
        sent_at: error ? nil : sent_at,
        clicked_at:,
        error:
      )
    end

    let(:rows) { stats.reminders.index_by(&:trigger) }

    it "lists every known trigger, even one never sent" do
      expect(rows.keys).to(include("welcome", "first_cards", *Reminders::Schedule.card_triggers))
      expect(rows["scheduled"].recent.to_h).to(eq(sent: 0, clicked: 0, studied: 0))
    end

    it "counts sent, clicked and studied after the letter on the same learner day, per period" do
      sent = now - 5.days
      clicker = create(:user)
      deliver!(clicker, trigger: "welcome", sent_at: sent, clicked_at: sent + 1.hour)
      review!(clicker, on: sent.to_date, at: sent + 2.hours)

      early = create(:user)
      deliver!(early, trigger: "welcome", sent_at: sent)
      review!(early, on: sent.to_date, at: sent - 2.hours)

      late = create(:user)
      earlier = now - 40.days
      deliver!(late, trigger: "due_cards", sent_at: earlier, clicked_at: earlier + 1.day)
      review!(late, on: earlier.to_date + 1, at: earlier + 1.day)
      deliver!(late, trigger: "due_cards", sent_at: earlier, error: "smtp")
      deliver!(late, trigger: "due_cards", sent_at: now - 70.days, clicked_at: now - 70.days)

      deliver!(create(:user, :admin), trigger: "welcome", sent_at: sent, clicked_at: sent)

      expect(rows["welcome"].recent.to_h).to(eq(sent: 2, clicked: 1, studied: 1))
      expect(rows["welcome"].previous.to_h).to(eq(sent: 0, clicked: 0, studied: 0))
      expect(rows["due_cards"].recent.to_h).to(eq(sent: 0, clicked: 0, studied: 0))
      expect(rows["due_cards"].previous.to_h).to(eq(sent: 1, clicked: 1, studied: 0))
    end

    it "reads the delivery day in the learner's time zone" do
      user = create(:user, time_zone: "America/Los_Angeles")
      sent = Time.utc(2026, 11, 20, 6)
      deliver!(user, trigger: "first_cards", sent_at: sent)
      review!(user, on: Date.new(2026, 11, 19), at: sent + 1.hour)

      expect(rows["first_cards"].recent.to_h).to(eq(sent: 1, clicked: 0, studied: 1))
    end
  end
end
