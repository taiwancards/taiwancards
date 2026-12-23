# frozen_string_literal: true

class NaturalizationController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable only: %i[show bank]

  def show
    @tokens = Huayu::Naturalization.tokens(Huayu::Naturalization.route_texts)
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

  def submitted
    raw = params[:answers]
    raw.is_a?(ActionController::Parameters) ? raw.permit(*raw.keys.grep(/\A\d{1,3}\z/)).to_h : {}
  end
end
