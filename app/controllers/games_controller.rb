# frozen_string_literal: true

class GamesController < ApplicationController
  include DeferredParts
  include SharedMarkup

  allow_unauthenticated_access
  publicly_cacheable
  deferred_parts :part
  helper_method :words_of
  GAMES = Huayu::GamesImporter::GAMES
  CATEGORIES = Huayu::GamesImporter::CATEGORIES

  before_action :load_boards

  def show
    @active = @boards.find { |name| name == params[:game] } || @boards.first
    @lexeme_ids, @sections = contents(@active)
    @section = params[:section]
    raise ActiveRecord::RecordNotFound if @section && !listed?
  end

  def part
    @active = params[:game]
    @section = params[:section]
    @sections = contents(@active).last
    raise ActiveRecord::RecordNotFound unless listed?

    render_part("game-#{@section}", words_of(@section))
  end

  private

  def listed? = @active == params[:game] && @sections.key?(@section)

  def load_boards
    @collection = Collection.curated.find_by(kind: :games)
    @counts = counts
    @boards = GAMES.select { |name| @counts[name].to_i.positive? }
  end

  def visibility = Lexeme.visibility_key(current_user)

  def scope
    return Lexeme.none if @collection.nil?

    @collection.lexemes.visible_to(current_user)
  end

  def counts
    ContentCache.fetch("games/counts", visibility) do
      scope.reorder(nil).group(Arel.sql("lexemes.data -> 'game' ->> 'name'")).count
    end
  end

  def contents(game)
    return [[], {}] if game.nil?

    ContentCache.fetch("games/contents", game, visibility) do
      rows = ordered(game).pluck(Arel.sql("lexemes.id"), Arel.sql("lexemes.data -> 'game' ->> 'category'"))
      [rows.map(&:first), rows.map(&:last).tally.slice(*CATEGORIES)]
    end
  end

  def ordered(game)
    scope
      .where("lexemes.data -> 'game' ->> 'name' = ?", game)
      .order(Arel.sql("collection_items.position"))
  end

  def words_of(category)
    shared_partial("games/words", @active, category, visibility, shared: current_user.nil?) do
      {lexemes: ordered(@active).where("lexemes.data -> 'game' ->> 'category' = ?", category).to_a}
    end
  end
end
