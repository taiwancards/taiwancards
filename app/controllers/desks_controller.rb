# frozen_string_literal: true

class DesksController < ApplicationController
  allow_unauthenticated_access only: :show
  publicly_cacheable only: :show

  def show
    return render("doors/home") unless authenticated?

    Study::Upkeep.new(current_user).refresh
    @home = Learn::Home.new(current_user)
    @next_step = Learn::NextStep.new(current_user).call
    @start_path = study_path(mode: @home.layout == "classes" ? "decks" : "today")
    @discovery = Learn::Discovery.new(current_user).call(except: @next_step.kind)
  end
end
