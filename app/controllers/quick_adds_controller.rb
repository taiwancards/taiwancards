# frozen_string_literal: true

class QuickAddsController < ApplicationController
  TOAST_HOST = "#desk-sheet[open], body:not(:has(#desk-sheet[open]))"

  def show
    lexeme = find_lexeme || raise(ActiveRecord::RecordNotFound)
    render(partial: "quick_adds/frame", locals: {lexeme:})
  end

  def create
    lexeme = find_lexeme
    return answer(t("desks.quick_add_failed"), alert: true) if lexeme.nil?

    desk = params.key?(:new_desk) ? new_desk : target_desk
    return answer(t("desks.full", limit: Collection::MAX_ITEMS), lexeme:, alert: true) unless place(desk, lexeme)

    answer(t("desks.quick_added", name: desk.name), lexeme:, desk:, inside: true)
  end

  def destroy
    lexeme = find_lexeme
    desk = Collection.desks_for(current_user).find_by(id: numeric_id(params[:collection_id]))
    return answer(t("desks.quick_add_failed"), lexeme:, alert: true) if lexeme.nil? || desk.nil?

    desk.remove_lexemes([lexeme.id])
    answer(t("desks.quick_removed", name: desk.name), lexeme:, desk:, inside: false)
  end

  private

  def find_lexeme
    Lexeme.visible_to(current_user).find_by(id: numeric_id(params[:lexeme_id]))
  end

  def place(desk, lexeme)
    present = desk.collection_items.exists?(lexeme_id: lexeme.id)
    return false if !present && desk.add_lexeme(lexeme).zero?

    Lexemes::Activator.new(user: current_user).call(lexeme)
    desk.touch_used!
    true
  end

  def target_desk
    if params[:collection_id].present?
      found = Collection.desks_for(current_user).find_by(id: numeric_id(params[:collection_id]))
      return found if found
    end

    Collection.desks_for(current_user).recent.first || new_desk
  end

  def new_desk
    Collections::DeskBuilder.new(user: current_user).call(lexemes: [], name: params[:new_desk].to_s)
  end

  def answer(message, lexeme: nil, desk: nil, inside: nil, alert: false)
    respond_to do |format|
      format.turbo_stream do
        render(turbo_stream: [*buttons(lexeme), sheet_row(lexeme, desk, inside), toast(message, alert)].compact)
      end

      format.html { redirect_back(fallback_location: desks_path, flash: {(alert ? :alert : :notice) => message}) }
    end
  end

  def buttons(lexeme)
    return [] if lexeme.nil?

    DesksHelper::QUICK_ADD_VARIANTS.map do |variant|
      turbo_stream.replace_all(
        "[data-quick-add=\"#{variant}-#{lexeme.id}\"]",
        partial: "shared/quick_add",
        locals: {lexeme:, variant:}
      )
    end
  end

  def sheet_row(lexeme, desk, inside)
    return if lexeme.nil? || desk.nil?

    row = {partial: "quick_adds/row", locals: {lexeme:, desk:, inside:}}
    if desk.previously_new_record?
      turbo_stream.prepend_all("[data-desk-sheet-list=\"#{lexeme.id}\"]", **row)
    else
      turbo_stream.replace_all("[data-desk-sheet-row=\"#{lexeme.id}-#{desk.id}\"]", **row)
    end
  end

  def toast(message, alert)
    turbo_stream.append_all(TOAST_HOST, partial: "shared/toast", locals: {message:, alert:})
  end
end
