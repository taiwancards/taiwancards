# frozen_string_literal: true

class WenyanController < ApplicationController
  include ProgressMarks

  allow_unauthenticated_access
  publicly_cacheable

  before_action :lead_to_idioms, unless: -> { Locales.wenyan? }

  def index
    @parts = Huayu::WenyanLessons.parts.index_with { |part| Huayu::WenyanLessons.in_part(part) }
    @eras = Huayu::WenyanLessons.eras
  end

  def show
    @lesson = Huayu::WenyanLessons.find(params[:id])
    raise ActiveRecord::RecordNotFound if @lesson.nil?

    @previous, @next = Huayu::WenyanLessons.neighbors(@lesson)
    @entries = Huayu::CalligraphyWords.new([*@lesson.modern_words, *@lesson.idiom]).call
    @retelling = retold(@lesson.modern)
    @known_ids = known_lexeme_ids(token_lexeme_ids(Array(@retelling)))
  end

  private

  def retold(modern)
    return if modern.nil?

    sentences = modern["zh"].scan(/.+?[。？！]」?|.+\z/)
    analyzer = Huayu::TextAnalyzer.new(locale: I18n.locale)
    lines = sentences.zip(analyzer.analyze_lines(sentences, places: true))
    @place_spans = analyzer.place_spans
    lines
  end

  def lead_to_idioms = redirect_to(chengyu_path)
end
