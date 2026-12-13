# frozen_string_literal: true

class ResearchRating < ApplicationRecord
  VERDICTS = (1..4)
  NOTE_LIMIT = 2000
  ELAPSED_LIMIT = 1.day.in_milliseconds.to_i
  BATCH_LIMIT = 1000

  belongs_to(
    :participant,
    class_name: "ResearchParticipant",
    foreign_key: :research_participant_id,
    inverse_of: :ratings
  )

  validates :item_key, presence: true
  validates :verdict, inclusion: {in: VERDICTS}, allow_nil: true

  def self.record!(participant:, item:, verdict:, marks:, note:, elapsed_ms:, batch:)
    upsert(
      {
        research_participant_id: participant.id,
        item_key: item.key,
        verdict: verdict_from(verdict),
        marks: marks_within(marks, item.text),
        note: note.to_s.strip.first(NOTE_LIMIT).presence,
        elapsed_ms: whole(elapsed_ms, 0..ELAPSED_LIMIT),
        batch: whole(batch, 1..BATCH_LIMIT)
      },
      unique_by: %i[research_participant_id item_key],
      update_only: %i[verdict marks note elapsed_ms batch]
    )
  end

  def self.verdict_from(value)
    number = whole(value, VERDICTS)
    return number if number

    raise ArgumentError, "verdict" unless value.nil? || value == ""

    nil
  end

  def self.marks_within(marks, text)
    length = text.each_char.count
    Array(marks).filter_map { |mark| whole(mark, 0...length) }.uniq.sort
  end

  def self.whole(value, range)
    number = Integer(value, exception: false) if value.is_a?(Integer) || value.is_a?(String)
    number if number && range.cover?(number)
  end
end
