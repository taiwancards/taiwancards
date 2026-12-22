# frozen_string_literal: true

class CharacterSheetsController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  def show
    @level = params[:id].to_i
    raise ActiveRecord::RecordNotFound unless Huayu::CharacterSheet.level?(@level)

    @rows = ContentCache.fetch("character_sheet", @level, I18n.locale) {
      Huayu::CharacterSheet.new(level: @level).rows
    }
  end
end
