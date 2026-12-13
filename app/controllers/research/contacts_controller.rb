# frozen_string_literal: true

module Research
  class ContactsController < ApplicationController
    include ResearchVisit

    before_action :refuse_while_paused

    rate_limit(to: 30, within: 10.minutes, name: "research-contact", with: -> { refuse_too_fast })

    def create
      return head(:forbidden) if participant.batches_done.zero?
      return head(:conflict) if participant.contact_left?

      contact = ResearchContact.from(given, edition:)
      return render(json: {errors: contact.errors.attribute_names}, status: :unprocessable_content) if contact.invalid?

      saved = ResearchContact.transaction do
        participant.leave_contact! && contact.save!
      end

      head(saved ? :created : :conflict)
    end

    private

    def given
      contact = params[:contact]
      contact.is_a?(ActionController::Parameters) ? contact : {}
    end
  end
end
