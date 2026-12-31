# frozen_string_literal: true

module Study
  class Undo
    PURPOSE = "study-undo"
    LIFETIME = 1.day
    FIELDS = %w[
      state
      step
      stability
      slow_stability
      fast_stability
      difficulty
      due_at
      last_reviewed_at
      activated_at
      reps
      lapses
    ].freeze

    class << self
      def snapshot(memory)
        memory.attributes.slice(*FIELDS).transform_values { |value| value.acts_like?(:time) ? value.iso8601(6) : value }
      end

      def token(review, before)
        verifier.generate({"review" => review.id, "before" => before}, purpose: PURPOSE, expires_in: LIFETIME)
      end

      def call(user, token)
        payload = verifier.verified(token.to_s, purpose: PURPOSE)
        review = payload && LexemeReview.owned_by(user).find_by(id: payload["review"])
        return false if review.nil?

        memory = review.lexeme_memory
        memory.with_lock do
          next false unless memory.lexeme_reviews.maximum(:id) == review.id

          memory.update!(payload["before"])
          review.destroy!
          true
        end
      end

      private

      def verifier = Rails.application.message_verifier(PURPOSE)
    end
  end
end
