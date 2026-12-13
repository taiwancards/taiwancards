# frozen_string_literal: true

module Research
  class Export
    def initialize(io: $stdout)
      @io = io
    end

    def call
      ResearchParticipant.includes(:ratings).order(:id).find_each { |participant| @io.puts(line(participant).to_json) }
    end

    private

    def line(participant)
      {
        participant: participant.id,
        edition: participant.edition,
        background: participant.background,
        comment: participant.comment,
        batches_done: participant.batches_done,
        source_code: participant.source_code,
        consented_at: participant.consented_at&.utc&.iso8601,
        created_at: participant.created_at.utc.iso8601,
        ratings: participant.ratings.sort_by(&:id).map { |rating| rating_line(rating) }
      }
    end

    def rating_line(rating)
      {
        key: rating.item_key,
        verdict: rating.verdict,
        marks: rating.marks,
        note: rating.note,
        elapsed_ms: rating.elapsed_ms,
        batch: rating.batch,
        updated_at: rating.updated_at.utc.iso8601
      }
    end
  end
end
