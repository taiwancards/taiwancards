# frozen_string_literal: true

class SyllablesController < ApplicationController
  include SharedMarkup

  allow_unauthenticated_access
  publicly_cacheable

  def show
    @groups = shared_partial("syllables/groups")
    @clips = Huayu::SyllableChart.size
    @bases = Huayu::SyllableChart.bases
    @voices = Huayu::SyllableChart.voices
    @templates = Huayu::SyllableChart.templates
  end
end
