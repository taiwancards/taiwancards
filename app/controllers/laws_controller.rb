# frozen_string_literal: true

class LawsController < ApplicationController
  include SharedMarkup

  allow_unauthenticated_access
  publicly_cacheable

  def index
    @topics = Huayu::EverydayLaw.by_topic
    @forms = shared_partial("laws/forms") do
      @token_keys = true
      analyze(listed_lines) && {forms: Huayu::EverydayLaw.forms, phones: Huayu::EverydayLaw.phones}
    end
  end

  def tokens
    render(json: shared_tokens("laws") { analyze(listed_lines).values })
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

  def listed_lines = [*Huayu::EverydayLaw.forms.map(&:example), *Huayu::EverydayLaw.phones.map(&:name)]

  def analyze(lines)
    @tokens = Huayu::TextAnalyzer.new(locale: I18n.locale).analyze_map(lines)
  end
end
