# frozen_string_literal: true

class CultureController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  def index
    notes = Huayu::CourseLessons.culture_notes.select { |note| note.present_in?(I18n.locale) }
    linked, @unlinked = notes.partition { |note| Huayu::CourseLessons.lessons_with_note(note).any? }
    @lessons = linked.index_with { |note| Huayu::CourseLessons.lessons_with_note(note) }
    by_stage = linked.sort_by { |note| @lessons[note].first.number }.group_by { |note| @lessons[note].first.stage }
    @stages = Huayu::CourseLessons.stages.select { |stage| by_stage.key?(stage.slug) }
    @notes = by_stage
  end
end
