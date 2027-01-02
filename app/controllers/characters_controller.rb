# frozen_string_literal: true

class CharactersController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable
  include Paginated
  include Filtered
  include ProgressMarks
  include DeferredParts

  filtered_by :q
  deferred_parts :words

  PER_PAGE = 96
  LAST_PAGE = 100

  def index
    scope = Lexeme.where(kind: :character)
    scope = scope.where("data ->> 'radical' = ?", params[:radical]) if params[:radical].present?
    @component = params[:component].presence
    scope = scope.where("data -> 'etymology' ->> 'semantic' = ?", @component) if @component
    scope = scope.where("text ILIKE ?", "%#{params[:q]}%") if params[:q].present?

    @radicals = radical_facets
    content_key = ["characters", params[:radical], @component, params[:q]].join("|")
    page, = paginate(scope.frequency_order, per_page: PER_PAGE, content_key: content_key)
    @characters = page.to_a
    @studied_ids = started_lexeme_ids(@characters.map(&:id))
  end

  def show
    @text = params[:text]
    lexeme = Lexeme.find_by(kind: :character, text: @text)
    return render(:missing, status: :not_found) if lexeme.nil?

    @profile = Huayu::CharacterProfile.new(lexeme, user: current_user)
    @word = Lexeme.visible_to(current_user).where(kind: Lexeme::DICTIONARY_KINDS, text: @text).order(:kind).first
    @liangci = Liangci::Sidecar.new(user: current_user).call(lexeme)
    @particle = Zhuci::Finder.call(@text)
    @word = nil if @particle&.data&.dig("sole_sense") && @particle.text == @text
    @thesaurus = Lexemes::Thesaurus.new(user: current_user).call(lexeme)
    @taught_in = Huayu::CourseLessons.taught_character(@text)
  end

  def words
    lexeme = Lexeme.find_by!(kind: :character, text: params[:text])
    profile = Huayu::CharacterProfile.new(lexeme, user: current_user)
    key = params[:reading].to_s.presence_in(profile.word_keys) || raise(ActiveRecord::RecordNotFound)
    place = params[:place].to_s.presence_in(Huayu::CharacterWords::PLACES) || "all"
    page = params[:page].to_i.clamp(1, LAST_PAGE)
    listing = profile.words(key).listing(place:, page:)

    partial = page == 1 ? "characters/words" : "characters/word_cards"
    render_part(helpers.character_words_frame(key, place, page), view_context.render(partial, lexeme:, key:, listing:))
  end

  def strokes
    raw = Huayu::StrokeData.raw(params[:text])
    return head(:not_found) if raw.nil?

    expires_in(1.year, public: true)
    render(plain: raw, content_type: "application/json")
  end

  private

  def radical_facets
    ContentCache.fetch("characters/radicals") do
      Lexeme
        .where(kind: :character)
        .where("data ->> 'radical' IS NOT NULL")
        .group("data ->> 'radical'")
        .order(Arel.sql("count(*) DESC"))
        .count
    end
  end
end
