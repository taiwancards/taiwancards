# frozen_string_literal: true

class GradedController < ApplicationController
  allow_unauthenticated_access only: %i[index series show]
  publicly_cacheable only: %i[index series show]

  before_action :set_shelf, only: %i[index series show]
  before_action :set_text, only: %i[show complete words]
  before_action :settle_address, only: :show

  def index
    @levels = Graded::Library.levels.map { |id| Graded::Levels.find(id) }
    @open = params[:level] || @shelf&.level&.id || @levels.first&.id
    redirect_to(graded_path) if params[:level] && @levels.none? { |level| level.id == params[:level] }
  end

  def series
    @series = params[:level]
    @texts = Graded::Library.texts(@series)
    redirect_to(graded_path) if @texts.empty?
  end

  def show
    @level = Graded::Levels.find(@text.level)
    @texts = Graded::Library.texts(@text.group)
    @readings = Graded::Readings.new.lines(@text)
    analyzer = Huayu::TextAnalyzer.new(locale: I18n.locale)
    @tokens = tokens_for(@text, analyzer:, places: true)
    @place_spans = analyzer.place_spans
    @quiz = Graded::Quiz.new(@text, tokens: @tokens)
    @spoken = Graded::Spoken.for(@text)
    @spoken_known = Lexeme.where(kind: Lexeme::DICTIONARY_KINDS, text: @spoken.flat_map(&:others)).pluck(:text).to_set
    @following = Graded::Library.following(@text)
    @previous = Graded::Library.previous(@text)
    @words = text_words(@tokens) if current_user
  end

  def words
    added = text_words(tokens_for(@text)).add_fresh
    redirect_to(graded_text_path(level: @text.group, id: @text.id), notice: t("graded.words_added", count: added))
  end

  def complete
    total = Graded::Quiz.new(@text, tokens: tokens_for(@text)).size if params[:score].present?
    GradedCompletion.record(user: current_user, text_id: @text.id, score: params[:score].to_i, total:)
    following = Graded::Library.following(@text)
    target = if following
      graded_text_path(level: following.group, id: following.id)
    else
      helpers.graded_shelf_path(@text)
    end
    redirect_to(target, notice: t("graded.saved"))
  end

  private

  def set_shelf
    @shelf = current_user && Graded::Shelf.new(current_user)
  end

  def text_words(tokens) = Graded::TextWords.new(tokens.values.flatten, user: current_user)

  def tokens_for(text, analyzer: Huayu::TextAnalyzer.new(locale: I18n.locale), places: false)
    analyzer.analyze_map(text.lines.map(&:zh), places:)
  end

  def set_text
    @text = Graded::Library.find(params[:id])
    redirect_to(graded_path) if @text.nil?
  end

  def settle_address
    return if @text.group == params[:level]

    redirect_to(graded_text_path(level: @text.group, id: @text.id), status: :moved_permanently)
  end
end
