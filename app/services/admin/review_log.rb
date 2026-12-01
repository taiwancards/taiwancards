# frozen_string_literal: true

module Admin
  class ReviewLog
    DELETED = "deleted"
    OUTCOMES = %w[failed hard passed].freeze
    RATINGS = Fsrs::Scheduler::RATINGS
    TOP = 12

    Day = Data.define(:date, :learners, :reviews, :cards, :blocks)
    Block = Data.define(:user_id, :user, :reviews, :cards, :ratings, :swipes) do
      def deleted? = user_id.nil?

      def by_kind = swipes.group_by { |swipe| swipe.card.kind }.sort_by { |kind, _| Lexeme.kinds.fetch(kind) }.to_h
    end

    Swipe = Data.define(:card, :times, :outcome, :facets)
    Tally = Data.define(:card, :count)
    Summary = Data.define(:days, :first_on, :last_on, :reviews, :cards, :frequent, :failed)
    Result = Data.define(:days, :summary)

    def self.learners
      reviewed = LexemeReview.where("lexeme_reviews.user_id = users.id").arel.exists
      User.where(reviewed).order(:email).to_a
    end

    def self.deleted_reviews? = LexemeReview.where(user_id: nil).exists?

    attr_reader :learner, :from, :to, :facet

    def initialize(learner: nil, from: nil, to: nil, facet: nil)
      @learner = learner
      @from = from
      @to = to
      @facet = facet.presence_in(LexemeReview.facets.keys)
    end

    def deleted? = learner == DELETED

    def user = learner.is_a?(User) ? learner : nil

    def day_count = scope.distinct.count(:reviewed_on)

    def days
      scope
        .group(:reviewed_on)
        .order(reviewed_on: :desc)
        .select(
          :reviewed_on,
          "COUNT(*) AS reviews",
          "COUNT(DISTINCT COALESCE(lexeme_reviews.user_id, 0)) AS learners",
          "COUNT(DISTINCT lexeme_reviews.lexeme_id) AS cards"
        )
    end

    def load(page)
      totals = page.to_a
      dates = totals.map(&:reviewed_on)
      blocks = dates.empty? ? [] : block_rows(dates)
      swipes = dates.empty? ? [] : swipe_rows(dates)
      summary = summary_rows if learner
      cards = cards_for([*swipes.map { |row| row[:lexeme_id] }, *summary_card_ids(summary)])
      users = users_for(blocks.map { |row| row[:user_id] })

      Result.new(
        days: build_days(totals, blocks, swipes, cards, users),
        summary: summary && build_summary(summary, cards)
      )
    end

    private

    def scope
      base = LexemeReview.all
      base = base.where(reviewed_on: from..) if from
      base = base.where(reviewed_on: ..to) if to
      base = base.where(facet:) if facet
      return base unless learner

      base.where(user_id: deleted? ? nil : learner.id)
    end

    def block_rows(dates)
      columns = {
        reviewed_on: "lexeme_reviews.reviewed_on",
        user_id: "lexeme_reviews.user_id",
        reviews: "COUNT(*)",
        cards: "COUNT(DISTINCT lexeme_reviews.lexeme_id)",
        **RATINGS.to_h { |name, value| [name, "COUNT(*) FILTER (WHERE lexeme_reviews.rating = #{Integer(value)})"] }
      }

      scope
        .where(reviewed_on: dates)
        .group(:reviewed_on, :user_id)
        .order(Arel.sql("COUNT(*) DESC"), :user_id)
        .pluck(*columns.values.map { |sql| Arel.sql(sql) })
        .map { |values| columns.keys.zip(values).to_h }
    end

    def swipe_rows(dates)
      columns = {
        reviewed_on: "lexeme_reviews.reviewed_on",
        user_id: "lexeme_reviews.user_id",
        lexeme_id: "lexeme_reviews.lexeme_id",
        times: "COUNT(*)",
        outcome: outcome_sql,
        facets: "ARRAY_AGG(DISTINCT lexeme_reviews.facet ORDER BY lexeme_reviews.facet)"
      }

      scope
        .where(reviewed_on: dates)
        .group(:reviewed_on, :user_id, :lexeme_id)
        .order(Arel.sql("MIN(lexeme_reviews.reviewed_at)"), :lexeme_id)
        .pluck(*columns.values.map { |sql| Arel.sql(sql) })
        .map { |values| columns.keys.zip(values).to_h }
    end

    def outcome_sql
      failed, hard, passed = OUTCOMES
      "CASE WHEN BOOL_OR(lexeme_reviews.rating = #{Integer(RATINGS[:again])}) THEN '#{failed}' " \
        "WHEN BOOL_OR(lexeme_reviews.rating = #{Integer(RATINGS[:hard])}) THEN '#{hard}' ELSE '#{passed}' END"
    end

    def summary_rows
      days, first_on, last_on, reviews, cards = scope.pick(
        Arel.sql("COUNT(DISTINCT lexeme_reviews.reviewed_on)"),
        Arel.sql("MIN(lexeme_reviews.reviewed_on)"),
        Arel.sql("MAX(lexeme_reviews.reviewed_on)"),
        Arel.sql("COUNT(*)"),
        Arel.sql("COUNT(DISTINCT lexeme_reviews.lexeme_id)")
      )

      {
        days:,
        first_on:,
        last_on:,
        reviews:,
        cards:,
        frequent: ranked(scope),
        failed: ranked(scope.where(rating: RATINGS[:again]))
      }
    end

    def ranked(relation)
      relation.group(:lexeme_id).order(Arel.sql("COUNT(*) DESC"), :lexeme_id).limit(TOP).count.to_a
    end

    def summary_card_ids(summary)
      return [] unless summary

      [*summary[:frequent], *summary[:failed]].map(&:first)
    end

    def cards_for(ids)
      return {} if ids.empty?

      Lexeme
        .where(id: ids.uniq)
        .select(:id, :text, :kind, Arel.sql("lexemes.data->>'grammar_slug' AS lesson"))
        .index_by(&:id)
    end

    def users_for(ids)
      return {user.id => user} if user

      wanted = ids.compact.uniq
      wanted.empty? ? {} : User.where(id: wanted).index_by(&:id)
    end

    def build_days(totals, blocks, swipes, cards, users)
      swipes_by_block = swipes.group_by { |row| row.values_at(:reviewed_on, :user_id) }
      blocks_by_day = blocks.group_by { |row| row[:reviewed_on] }

      totals.map do |total|
        Day.new(
          date: total.reviewed_on,
          learners: total.learners,
          reviews: total.reviews,
          cards: total.cards,
          blocks: blocks_by_day.fetch(total.reviewed_on, []).map do |row|
            build_block(row, swipes_by_block.fetch([row[:reviewed_on], row[:user_id]], []), cards, users)
          end
        )
      end
    end

    def build_block(row, swipes, cards, users)
      Block.new(
        user_id: row[:user_id],
        user: users[row[:user_id]],
        reviews: row[:reviews],
        cards: row[:cards],
        ratings: RATINGS.keys.index_with { |name| row[name] },
        swipes: swipes.filter_map do |swipe|
          card = cards[swipe[:lexeme_id]]
          next unless card

          Swipe.new(
            card:,
            times: swipe[:times],
            outcome: swipe[:outcome],
            facets: swipe[:facets].map { |value| LexemeReview.facets.key(value) }
          )
        end
      )
    end

    def build_summary(rows, cards)
      tallies = -> (pairs) { pairs.filter_map { |id, count| Tally.new(card: cards[id], count:) if cards[id] } }

      Summary.new(
        **rows.slice(:days, :first_on, :last_on, :reviews, :cards),
        frequent: tallies.call(rows[:frequent]),
        failed: tallies.call(rows[:failed])
      )
    end
  end
end
