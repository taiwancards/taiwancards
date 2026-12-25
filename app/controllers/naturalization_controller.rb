# frozen_string_literal: true

class NaturalizationController < ApplicationController
  include SharedMarkup

  allow_unauthenticated_access
  publicly_cacheable only: %i[show tokens bank]

  def show
    @routes = shared_partial("naturalization/routes", helpers.zhuyin_position_for(:text)) do
      @token_keys = true
      @tokens = route_tokens
      {}
    end
  end

  def tokens
    render(json: shared_tokens("naturalization") { route_tokens.values })
  end

  def bank
    @bank = params[:bank]
    @topics = Huayu::Naturalization.topics(@bank)
    @topic = params[:topic] ? @topics.find { |topic| topic.id == params[:topic] } : @topics.first
    raise ActiveRecord::RecordNotFound if @topic.nil?

    @tokens = Huayu::Naturalization.tokens(@topic.questions.flat_map(&:texts))
  end

  def test
    @questions = Huayu::Naturalization.draw
    @tokens = Huayu::Naturalization.tokens(@questions.flat_map(&:texts))
  end

  def result
    @mark = Huayu::Naturalization.mark(submitted)
    return redirect_to(naturalization_test_path) if @mark.nil?

    @tokens = Huayu::Naturalization.tokens(@mark.missed.flat_map(&:texts))
  end

  private

  def route_tokens = Huayu::Naturalization.tokens(Huayu::Naturalization.route_texts)

  def submitted
    raw = params[:answers]
    raw.is_a?(ActionController::Parameters) ? raw.permit(*raw.keys.grep(/\A\d{1,3}\z/)).to_h : {}
  end
end
