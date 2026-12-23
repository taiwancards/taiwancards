# frozen_string_literal: true

class ExamSpeakingController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable only: :show

  def show
    raise ActiveRecord::RecordNotFound unless Huayu::TocflSpeaking.available?

    @by_band = Huayu::TocflSpeaking.tasks.group_by(&:band)
  end
end
