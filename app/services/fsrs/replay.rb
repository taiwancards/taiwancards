# frozen_string_literal: true

module Fsrs
  class Replay
    BATCH = 500
    CLOSE = 1e-6

    def initialize(rng: Random.new)
      @rng = rng
    end

    def call
      counts = Hash.new(0)
      LexemeMemory
        .where(id: LexemeReview.select(:lexeme_memory_id))
        .where.not(stability: nil)
        .in_batches(of: BATCH) { |batch| replay(batch, counts) }
      counts
    end

    private

    def replay(batch, counts)
      histories = LexemeReview
        .where(lexeme_memory_id: batch.pluck(:id))
        .order(:reviewed_at, :id)
        .group_by(&:lexeme_memory_id)

      batch.includes(:user).find_each do |memory|
        history = histories.fetch(memory.id)
        state = remembered(memory, history) if from_reviews?(memory, history.last)
        next counts[:kept] += 1 if state.nil?

        memory.update_columns(changes(memory, history.last, state))
        counts[:replayed] += 1
      end
    end

    def from_reviews?(memory, review)
      review.stability_after.present? && close?(memory.stability, review.stability_after)
    end

    def changes(memory, review, state)
      due = rescheduled?(memory, review) ? {due_at: next_due(memory, state)} : {}

      {stability: model.days_kept(state), **state.to_h, **due}
    end

    def next_due(memory, state) = scheduler_for(memory.user).due_after(state, memory.last_reviewed_at)

    def remembered(memory, history)
      first, *later = unbroken(history)
      start = scheduler_for(memory.user).restore(stability: first.stability_before, difficulty: first.difficulty_before)
      return if start.nil? && first.state_before != LexemeMemory.states.fetch("unseen")

      state = start ? model.next(start, first.elapsed_days.to_f, first.rating) : model.first(first.rating)
      [first, *later].each_cons(2).reduce(state) { |known, (previous, review)|
        model.next(known, (review.reviewed_at - previous.reviewed_at) / Scheduler::DAY, review.rating)
      }
    end

    def unbroken(history)
      history.slice_when { |previous, review| !close?(review.stability_before, previous.stability_after) }.to_a.last
    end

    def close?(one, other) = one.present? && other.present? && (one - other).abs < CLOSE

    def rescheduled?(memory, review)
      memory.state_review? && memory.due_at && review.due_after && (memory.due_at - review.due_after).abs < 1
    end

    def scheduler_for(user)
      retention = Study::Preferences.for(user).desired_retention
      (@schedulers ||= {})[retention] ||= Scheduler.new(
        parameters: Parameters.default(desired_retention: retention),
        rng: @rng
      )
    end

    def model = @model ||= Model.new
  end
end
