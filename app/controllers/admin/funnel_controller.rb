# frozen_string_literal: true

module Admin
  class FunnelController < ApplicationController
    before_action :require_admin

    def index
      funnel = Admin::Funnel.new
      @cohorts = funnel.cohorts
      @sources = funnel.sources
      @doors = funnel.doors
      activation = Admin::Activation.new
      @activation_cohorts = activation.cohorts
      @reminder_outcomes = activation.reminders
    end
  end
end
