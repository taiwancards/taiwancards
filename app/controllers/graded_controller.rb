# frozen_string_literal: true

class GradedController < ApplicationController
  allow_unauthenticated_access only: %i[index show]
  publicly_cacheable only: %i[index show]

  before_action :set_texts, only: %i[show complete words]
  before_action :set_text, only: %i[show complete words]

  def index
    @tiers = Graded::Levels.all.select { |tier| Graded::Library.texts(tier.id).any? }
    @series = Graded::Library.series
    @shelf = current_user && Graded::Shelf.new(current_user)
  end

  def show
    @cover = @tier.cover.call(@text.body)
    @readings = Graded::Readings.new.lines(@text)
    analyzer = Huayu::TextAnalyzer.new(locale: I18n.locale)
    @tokens = tokens_for(@text, analyzer:, places: true)
    @place_spans = analyzer.place_spans
    @quiz = Graded::Quiz.new(@text, tokens: @tokens)
    @following = Graded::Library.following(@text)
    @shelf = current_user && Graded::Shelf.new(current_user)
    @words = text_words(@tokens) if current_user
  end

  def words
    added = text_words(tokens_for(@text)).add_fresh
    redirect_to(graded_text_path(tier: @text.group, id: @text.id), notice: t("graded.words_added", count: added))
  end

  def complete
    total = Graded::Quiz.new(@text, tokens: tokens_for(@text)).size if params[:score].present?
    GradedCompletion.record(user: current_user, text_id: @text.id, score: params[:score].to_i, total:)
    following = Graded::Library.following(@text)
    target = following ? graded_text_path(tier: following.group, id: following.id) : graded_path
    redirect_to(target, notice: t("graded.saved"))
  end

  private

  def text_words(tokens) = Graded::TextWords.new(tokens.values.flatten, user: current_user)

  def tokens_for(text, analyzer: Huayu::TextAnalyzer.new(locale: I18n.locale), places: false)
    analyzer.analyze_map(text.lines.map(&:zh), places:)
  end

  def set_texts
    @texts = Graded::Library.texts(params[:tier])
    redirect_to(graded_path) if @texts.empty?
  end

  def set_text
    @text = params[:id].present? ? Graded::Library.find(params[:tier], params[:id]) : @texts.first
    return redirect_to(graded_tier_path(tier: params[:tier])) if @text.nil?

    @tier = Graded::Levels.find(@text.tier)
  end
end
