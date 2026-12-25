# frozen_string_literal: true

class MapController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable
  layout false, only: :card

  NAME_LIMIT = 60
  PARTS = 5

  def show
    @query = params[:q].to_s.strip.first(NAME_LIMIT)
    @chosen = Place.where.not(latitude: nil).find_by(chosen_params) if @query.present? && params[:kind].present?
  end

  def card
    @text = params[:name].to_s.strip.first(NAME_LIMIT)
    return head(:not_found) if @text.blank?

    @kind = params[:kind].to_s
    @tapped = @text
    @text = Huayu::TaiwanMap.road(@text) if @kind == "road"
    @county, @township = params.values_at(:county, :township).map(&:presence)
    @elevation = params[:elevation].to_i
    @place = place
    @kind_word = dictionary(Huayu::TaiwanMap.word(@kind)) unless Place.exists?(kind: @kind)
    @entry = dictionary(@text)
    @parts = parts if @entry.nil?
  end

  def search
    query = Huayu::TypedQuery.normalize(params[:q].to_s.first(NAME_LIMIT))
    render(json: Huayu::TaiwanMap.search(query).map { |found| helpers.map_result(found) })
  end

  private

  def chosen_params
    {text: @query, kind: params[:kind].to_s, county: params[:county].presence, township: params[:township].presence}
  end

  def place
    rows = Place.where(text: [@text, *Huayu::VariantForms.tai_twins(@text)])
    rows = rows.where(kind: @kind) if rows.exists?(kind: @kind)
    located = rows.where(county: @county) if @county
    located = located.where(township: @township) if located && @township && located.exists?(township: @township)
    located&.first || (rows.first if @county.nil?)
  end

  def dictionary(text)
    return if text.blank?

    Lexeme
      .where(kind: Lexeme::DICTIONARY_KINDS)
      .visible_to(current_user)
      .index_by_spelling(text, preference: Lexeme::DICTIONARY_KINDS)[text]
  end

  def parts
    Huayu::TextAnalyzer
      .new
      .analyze(@text)
      .filter_map(&:lexeme)
      .reject { |word| word.text.length < 2 }
      .uniq
      .first(PARTS)
  end
end
