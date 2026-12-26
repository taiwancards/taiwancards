# frozen_string_literal: true

module Admin
  class Activation
    WEEKS = 12
    TEN_REVIEWS = 10
    WEEK_LATER = 7
    PERIOD = 30

    Row = Data.define(:week, :signups, :rated, :ten, :second_day, :week_later, :second_day_base, :week_later_base)
    Period = Data.define(:sent, :clicked, :studied)
    Reminder = Data.define(:trigger, :recent, :previous)

    COHORTS = <<~SQL.squish
      WITH weeks AS (
        SELECT GENERATE_SERIES(:first_week::date, :last_week::date, INTERVAL '1 week')::date AS week
      ),
      people AS (
        SELECT u.id,
               DATE_TRUNC('week', u.created_at AT TIME ZONE 'UTC' AT TIME ZONE :zone)::date AS week,
               (u.created_at AT TIME ZONE 'UTC' AT TIME ZONE COALESCE(u.time_zone, :zone))::date AS signup_day,
               (:now::timestamp AT TIME ZONE 'UTC' AT TIME ZONE COALESCE(u.time_zone, :zone))::date AS today
        FROM users u
        WHERE NOT u.admin AND u.created_at >= :since AND u.created_at < :now
      ),
      firsts AS (
        SELECT p.id AS user_id, p.signup_day, f.first_on
        FROM people p CROSS JOIN LATERAL (
          SELECT r.reviewed_on AS first_on
          FROM lexeme_reviews r
          WHERE r.user_id = p.id
          ORDER BY r.reviewed_at
          LIMIT 1
        ) f
      ),
      reviews AS (
        SELECT f.user_id,
               (SELECT COUNT(*) FROM (SELECT 1 FROM lexeme_reviews r WHERE r.user_id = f.user_id LIMIT :ten) t) AS reviews,
               EXISTS (
                 SELECT 1 FROM lexeme_reviews r WHERE r.user_id = f.user_id AND r.reviewed_on <> f.first_on
               ) AS second_day,
               EXISTS (
                 SELECT 1 FROM lexeme_reviews r
                 WHERE r.user_id = f.user_id
                   AND r.reviewed_at >= (f.signup_day + :week_later - 1)::timestamp
                   AND r.reviewed_on >= f.signup_day + :week_later
               ) AS week_later
        FROM firsts f
      )
      SELECT w.week,
             COUNT(p.id) AS signups,
             COUNT(r.user_id) AS rated,
             COUNT(*) FILTER (WHERE r.reviews >= :ten) AS ten,
             COUNT(*) FILTER (WHERE r.second_day) AS second_day,
             COUNT(*) FILTER (WHERE r.week_later) AS week_later,
             COALESCE(BOOL_OR(p.today > p.signup_day), FALSE) AS second_day_open,
             COALESCE(BOOL_AND(p.today >= p.signup_day + :week_later), FALSE) AS week_later_open
      FROM weeks w
      LEFT JOIN people p ON p.week = w.week
      LEFT JOIN reviews r ON r.user_id = p.id
      GROUP BY w.week
      ORDER BY w.week DESC
    SQL

    REMINDERS = <<~SQL.squish
      WITH sent AS (
        SELECT d.trigger, d.user_id, d.sent_at, d.clicked_at,
               d.sent_at >= :recent AS recent,
               (d.sent_at AT TIME ZONE 'UTC' AT TIME ZONE COALESCE(u.time_zone, :zone))::date AS day
        FROM reminder_deliveries d JOIN users u ON u.id = d.user_id
        WHERE NOT u.admin AND d.sent_at >= :since AND d.sent_at < :now
      )
      SELECT s.trigger, s.recent,
             COUNT(*) AS sent,
             COUNT(s.clicked_at) AS clicked,
             COUNT(*) FILTER (WHERE EXISTS (
               SELECT 1 FROM lexeme_reviews r
               WHERE r.reviewed_on = s.day AND r.user_id = s.user_id AND r.reviewed_at >= s.sent_at
             )) AS studied
      FROM sent s
      GROUP BY s.trigger, s.recent
    SQL

    def initialize(now: Time.current)
      @now = now
    end

    def cohorts
      rows = query(
        COHORTS,
        first_week:,
        last_week: @now.to_date.beginning_of_week,
        since: first_week.in_time_zone,
        now: @now,
        zone:,
        ten: TEN_REVIEWS,
        week_later: WEEK_LATER
      )
        .map { |row| cohort(row) }
      [*rows, total(rows)]
    end

    def reminders
      counts = query(REMINDERS, recent: @now - PERIOD.days, since: @now - (PERIOD * 2).days, now: @now, zone:)
        .group_by { |row| row["trigger"] }
      triggers = [*known_triggers, *counts.keys.sort].uniq
      triggers.map do |trigger|
        periods = Array(counts[trigger]).index_by { |row| row["recent"] }
        Reminder.new(trigger:, recent: period(periods[true]), previous: period(periods[false]))
      end
    end

    private

    def first_week = @now.to_date.beginning_of_week - (WEEKS - 1).weeks

    def zone = Time.zone.tzinfo.name

    def known_triggers
      [Reminders::Schedule::WELCOME, "first_cards", *Reminders::Schedule.card_triggers]
    end

    def query(sql, **binds)
      ActiveRecord::Base.connection.select_all(ActiveRecord::Base.sanitize_sql_array([sql.squish, binds])).to_a
    end

    def cohort(row)
      signups = row["signups"]
      Row.new(
        week: row["week"],
        signups:,
        rated: row["rated"],
        ten: row["ten"],
        second_day: row["second_day"],
        week_later: row["week_later"],
        second_day_base: row["second_day_open"] ? signups : nil,
        week_later_base: row["week_later_open"] ? signups : nil
      )
    end

    def total(rows)
      Row.new(
        week: nil,
        signups: rows.sum(&:signups),
        rated: rows.sum(&:rated),
        ten: rows.sum(&:ten),
        second_day: rows.select(&:second_day_base).sum(&:second_day),
        week_later: rows.select(&:week_later_base).sum(&:week_later),
        second_day_base: rows.sum { |row| row.second_day_base.to_i },
        week_later_base: rows.sum { |row| row.week_later_base.to_i }
      )
    end

    def period(row)
      row ||= {}
      Period.new(sent: row.fetch("sent", 0), clicked: row.fetch("clicked", 0), studied: row.fetch("studied", 0))
    end
  end
end
