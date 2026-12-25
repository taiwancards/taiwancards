# frozen_string_literal: true

class AgeConfirmationsController < ApplicationController
  include AgeConfirmation

  allow_unauthenticated_access

  def create
    confirm_adult
    redirect_to(everyday_path(area: Lexeme::INTIMATE_TOPIC), status: :see_other)
  end
end
