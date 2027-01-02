# frozen_string_literal: true

class DesksController < ApplicationController
  allow_unauthenticated_access only: :show
  publicly_cacheable only: :show

  def show
    return render("doors/home") unless authenticated?

    Study::Upkeep.new(current_user).refresh
    @next_step = Learn::NextStep.new(current_user).call
    @home = Learn::Home.new(current_user)
    @steps = Learn::FirstSteps.new(current_user)
    return if @steps.show?

    @start_path = study_path(mode: @home.layout == "classes" ? "decks" : "today")
    @discovery = Learn::Discovery.new(current_user).call(except: @next_step.kind)
  end
end
