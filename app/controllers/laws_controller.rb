# frozen_string_literal: true

class LawsController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  def index
    @topics = Huayu::EverydayLaw.by_topic
    @forms = Huayu::EverydayLaw.forms
    @phones = Huayu::EverydayLaw.phones
    analyze([*@forms.map(&:example), *@phones.map(&:name)])
  end

  def show
    @topics = Huayu::EverydayLaw.by_topic
    @topic = params[:topic].presence_in(@topics.keys)
    raise ActiveRecord::RecordNotFound if @topic.nil?

    @articles = @topics.fetch(@topic)
    @words = Lexeme
      .where(kind: Lexeme::DICTIONARY_KINDS, text: @articles.flat_map(&:words))
      .visible_to(current_user)
      .in_order_of(:kind, Lexeme::DICTIONARY_KINDS)
      .to_a
      .uniq(&:text)
      .index_by(&:text)
    analyze(@articles.flat_map(&:lines))
  end

  private

  def analyze(lines)
    @tokens = Huayu::TextAnalyzer.new(locale: I18n.locale).analyze_map(lines)
  end
end
