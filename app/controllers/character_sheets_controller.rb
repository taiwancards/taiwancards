# frozen_string_literal: true

class CharacterSheetsController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  def show
    @level = params[:id].to_i
    @levels = Huayu::CharacterSheet.levels
    raise ActiveRecord::RecordNotFound unless @levels.include?(@level)

    @rows = ContentCache.fetch("character_sheet", Huayu::CharacterSheet.version, @level, I18n.locale) {
      Huayu::CharacterSheet.new(level: @level).rows
    }
  end
end
