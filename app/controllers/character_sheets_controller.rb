# frozen_string_literal: true

class CharacterSheetsController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  FIRST_ROWS = 20
  PART_ROWS = 100

  before_action :load_rows
  helper_method :sheet_part

  def show
    @whole = params[:all].present?
    @parts = @whole ? 0 : (@rows.size - FIRST_ROWS).clamp(0..).fdiv(PART_ROWS).ceil
  end

  def rows
    raise ActiveRecord::RecordNotFound if rows_of(part).blank?

    render(html: sheet_part(part))
  end

  private

  def load_rows
    @level = params[:id].to_i
    @levels = Huayu::CharacterSheet.levels
    raise ActiveRecord::RecordNotFound unless @levels.include?(@level)

    @rows = ContentCache.fetch("character_sheet", Huayu::CharacterSheet.version, @level, I18n.locale) {
      Huayu::CharacterSheet.new(level: @level).rows
    }
  end

  def part = params[:part].to_i

  def rows_of(part)
    return @rows.first(FIRST_ROWS) if part.zero?

    @rows[FIRST_ROWS + ((part - 1) * PART_ROWS), PART_ROWS]
  end

  def sheet_part(part)
    ContentCache
      .fetch("character_sheet_part", Huayu::CharacterSheet.version, @level, I18n.locale, part) {
        view_context.render(
          partial: "character_sheets/rows",
          locals: {rows: rows_of(part), bridged: @rows.any?(&:bridge)}
        )
      }
      .html_safe
  end

  def activity_details = {level: @level}

  def counted_format? = super && action_name != "rows"
end
