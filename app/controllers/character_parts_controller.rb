# frozen_string_literal: true

class CharacterPartsController < ApplicationController
  allow_unauthenticated_access

  def show
    @mode = requested_mode || Huayu::CharacterParts::MODES.first
    trainer = Huayu::CharacterParts.new(@mode)
    @levels = trainer.levels
    @level = requested_level || starting_level
    @items = @level ? trainer.items(@level) : []
    @results = current_user ? current_user.character_parts_results.fetch(@mode, {}) : {}
  end

  def create
    level = params[:level].to_s.to_i
    total = params[:total].to_s.to_i
    return head(:unprocessable_content) unless requested_mode && countable?(level, total)

    if current_user
      right = params[:right].to_s.to_i.clamp(0, total)
      current_user.record_character_parts_round!(requested_mode, level, [right, total])
      current_user.record_practice_run!(:character_parts)
    end

    head(:no_content)
  end

  private

  def requested_mode = params[:mode].to_s.presence_in(Huayu::CharacterParts::MODES)

  def requested_level = params[:level].to_s.to_i.presence_in(@levels)

  def starting_level
    reached = current_user&.level_grade.to_i
    @levels.reverse.find { |level| level <= reached } || @levels.first
  end

  def countable?(level, total)
    Huayu::CharacterParts::LEVELS.cover?(level) && total.between?(1, Huayu::CharacterParts::ROUND.fetch(requested_mode))
  end
end
