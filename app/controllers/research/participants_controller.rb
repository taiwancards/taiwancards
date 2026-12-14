# frozen_string_literal: true

module Research
  class ParticipantsController < ApplicationController
    include ResearchVisit

    before_action :refuse_while_paused
    before_action :participant, only: %i[update finish]

    rate_limit(to: 30, within: 10.minutes, only: :create, name: "research-join", with: -> { refuse_too_fast })
    rate_limit(to: 300, within: 10.minutes, only: :update, name: "research-answer", with: -> { refuse_too_fast })
    rate_limit(to: 60, within: 10.minutes, only: :finish, name: "research-finish", with: -> { refuse_too_fast })

    def create
      return head(:unprocessable_content) unless params[:consent] == true
      return head(:unprocessable_content) unless Turnstile.new.verify(params[:turnstile], host: request.host)

      joined = ResearchParticipant.transaction do
        ResearchParticipant
          .create!(
            edition:,
            source_code: ResearchParticipant.source_code(params[:source]),
            consented_at: Time.current
          )
          .tap { |participant| participant.answer!(background) }
      end

      render(json: {token: joined.token}, status: :created)
    end

    def update
      participant.answer!(background) if params.key?(:background)
      participant.remark!(params[:comment]) if params.key?(:comment)
      head(:no_content)
    end

    def finish
      render(json: {batches_done: participant.finish!(params[:batch]).batches_done})
    end

    private

    def background
      given = params[:background]
      given.is_a?(ActionController::Parameters) ? given.to_unsafe_h : {}
    end
  end
end
