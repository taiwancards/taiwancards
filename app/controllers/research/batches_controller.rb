# frozen_string_literal: true

module Research
  class BatchesController < ApplicationController
    include ResearchVisit

    before_action :refuse_while_paused

    rate_limit(to: 60, within: 10.minutes, name: "research-batch", with: -> { refuse_too_fast })

    def show
      return head(:forbidden) unless participant.adult? && participant.consented?

      render(json: BatchAssigner.new(participant).call.to_client)
    end
  end
end
