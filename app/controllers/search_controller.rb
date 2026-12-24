# frozen_string_literal: true

class SearchController < ApplicationController
  SUGGESTED_PLACES = 3

  def index
    @query = Huayu::TypedQuery.normalize(params[:q])

    if params[:frame].present?
      @page = Lexemes::Search.new(user: current_user).call(@query)
      @results = @page.results
      @places = Lexemes::PlaceSearch.new.call(@query, limit: SUGGESTED_PLACES)
      return render(partial: "results", layout: false)
    end

    @grammar_hits = Huayu::GrammarLessons.search(@query)
    @pair_hits = Huayu::WordPairs.search(@query)
    @corpus = Search::Corpus.new(user: current_user, params: params.merge(q: @query))
    if @corpus.sentences?
      @concordance = @corpus.concordance
    else
      @result = @corpus.call
      @compatibility = @corpus.compatibility
      @places = @corpus.page == 1 ? Lexemes::PlaceSearch.new.call(@query) : []
    end

    render(:index)
  end
end
