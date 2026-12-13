# frozen_string_literal: true

module Research
  class RatingsController < ApplicationController
    include ResearchVisit

    before_action :refuse_while_paused

    rate_limit(to: 1200, within: 10.minutes, name: "research-rate", with: -> { refuse_too_fast })

    def update
      item = Items.current(edition)[params[:key]]
      return head(:unprocessable_content) if item.nil?

      ResearchRating.record!(
        participant:,
        item:,
        verdict: params[:verdict],
        marks: params[:marks],
        note: params[:note],
        elapsed_ms: params[:elapsed_ms],
        batch: params[:batch]
      )
      head(:no_content)
    rescue ArgumentError
      head(:unprocessable_content)
    end
  end
end
