# frozen_string_literal: true

class StudySessionsController < ApplicationController
  include PracticeQueue

  MODES = %w[cram daily collection desk decks today redo mistakes].freeze

  def show
    @mode = params[:mode].presence_in(MODES) || "daily"
    @level_notice = Study::LevelClimb.new(current_user).call if Study::CardSet::RECOMMENDED_MODES.include?(@mode)
    @run = Study::Run.start(
      mode: @mode,
      size: params[:size],
      collection: find_collection,
      offset: params[:offset].to_i,
      beyond_limit: params[:beyond_limit]
    )
    drop_legacy_queues
    session[:study] = @run.state
    load_current
  end

  def review
    grade_facet(params[:lexeme_id], params[:facet], params[:rating], params[:elapsed_ms], study_state["sid"])
    resume
  end

  def undo
    Study::Undo.call(current_user, params[:token])
    resume
  end

  private

  def study_state = session[:study] || {}

  def resume
    @run = Study::Run.resume(study_state)
    @mode = @run.mode
    load_current

    respond_to do |format|
      format.turbo_stream { render(:review) }
      format.html { redirect_to(study_path(mode: @mode)) }
    end
  end

  def load_current
    @total = @run.total
    @done = @run.done
    @remaining = @run.remaining
    @shaky = @run.shaky
    @session_id = @run.session_id
    @examples = @run.examples?
    @daily = Study::DailyLoad.new(current_user)
    token = @run.head
    return load_mistakes if token.blank?

    lexeme_id, @facet = token.split(":")
    @lexeme = Lexeme.find_by(id: lexeme_id)
    @memory = @lexeme &&
      LexemeMemory.owned_by(Current.user).find_by(lexeme_id: @lexeme.id, facet: LexemeMemory.facets[@facet])
  end

  def load_mistakes
    @mistakes = Study::MistakeBook.new(current_user).any? || Study::TaskMistakes.new(current_user).any?
  end

  def find_collection
    return if params[:collection_id].blank?

    Collection.studyable_by(Current.user).find_by(id: params[:collection_id])
  end

  def grade_facet(lexeme_id, facet, rating, elapsed_ms, session_id)
    return if lexeme_id.blank? || facet.blank? || Study::Run::RATINGS.exclude?(rating)

    memory = LexemeMemory.owned_by(Current.user).find_by(lexeme_id:, facet: LexemeMemory.facets[facet])
    return if memory.nil?

    before = Study::Undo.snapshot(memory)
    review = Lexemes::ReviewProcessor.new.call(
      memory,
      rating: Study::Upkeep.new(Current.user).rating_for(memory, rating, elapsed_ms),
      elapsed_ms: elapsed_ms.presence&.to_i,
      session_id: session_id.presence
    )
    @undo = Study::Undo.token(review, before)
  end
end
