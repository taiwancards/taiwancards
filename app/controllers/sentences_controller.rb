# frozen_string_literal: true

class SentencesController < ApplicationController
  publicly_cacheable only: :show

  PER_PAGE = Sentences::Browse::PER_PAGE

  def index
    @browse = Sentences::Browse.new(user: current_user, params: params)
    @result = @browse.call
  end

  def show
    @reference = params[:id].to_s
    @sentence = locate(@reference)

    return render(:missing, status: :not_found) if @sentence.nil?
    return redirect_to(sentence_path(@sentence), status: :moved_permanently) if @reference != @sentence.to_param

    @breakdown = Sentences::Breakdown.new(@sentence).call
    @profile = @sentence.sentence_profile
    @grammar = Huayu::GrammarLessons.for_sentence(@sentence)
  end

  private

  def require_authentication
    return if authenticated? || Offline.rendering?

    redirect_to(login_examples_path(return_to: request.fullpath))
  end

  def locate(reference)
    scope = Lexeme.where(kind: :sentence).visible_to(current_user)

    return scope.find_by(public_id: reference) if reference.match?(Lexeme::PUBLIC_ID_FORMAT)
    return scope.find_by(id: reference) if reference.match?(/\A\d+\z/)

    nil
  end
end
