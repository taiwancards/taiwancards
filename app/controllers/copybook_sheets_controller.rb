# frozen_string_literal: true

class CopybookSheetsController < ApplicationController
  SOURCE = /\A(level|deck)-(\d+)\z/

  def show
    @scripts = Huayu::CopybookSheet.scripts
    @layout = Huayu::CopybookLayout.new(settings, @scripts)
    @decks = Collection.desks_for(current_user).arranged.where("items_count > 0").to_a
    kind, id = params[:from].to_s.match(SOURCE)&.captures
    @deck = @decks.find { |deck| deck.id == id.to_i } if kind == "deck"
    @level = id.to_i if kind == "level" && Huayu::CopybookSheet::LEVELS.cover?(id.to_i)
    @level ||= Huayu::CopybookSheet::LEVELS.first if @deck.nil?
    @text = params[:text].to_s.first(Huayu::CopybookSheet::TEXT_LIMIT)
    @sheet = Huayu::CopybookSheet.new(
      level: @level,
      deck: @deck,
      text: @text,
      part: params[:part].to_s,
      layout: @layout
    )
  end

  private

  def activity_details
    request.query_parameters.slice(*DownloadsController::PRINTED.fetch("copybook")).transform_values { |value|
      value.to_s.first(DownloadsController::SETTING_LIMIT)
    }
  end

  def settings
    params.slice(:tool, :script, :grid, :cell, :gray, :traced, :empty, :preset).to_unsafe_h
  end
end
