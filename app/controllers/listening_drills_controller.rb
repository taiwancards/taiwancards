# frozen_string_literal: true

class ListeningDrillsController < ApplicationController
  allow_unauthenticated_access

  def show
    @sets = Huayu::ListeningDrill.order
    @set = requested_set || current_user&.listening_set || @sets.first
    @items = Huayu::ListeningDrill.new(@set).items
    @results = current_user ? current_user.listening_results.slice(*Huayu::ListeningDrill.contrasts(@set)) : {}
  end

  def create
    return head(:unprocessable_content) if requested_set.nil?

    if current_user
      current_user.record_listening_round!(requested_set, submitted_results)
      current_user.record_practice_run!(:listening)
    end

    head(:no_content)
  end

  private

  def requested_set = params[:set].to_s.presence_in(Huayu::ListeningDrill::SETS)

  def submitted_results
    sent = params[:results]
    return {} unless sent.respond_to?(:to_unsafe_h)

    sent
      .to_unsafe_h
      .slice(*Huayu::ListeningDrill.contrasts(requested_set))
      .filter_map { |contrast, counts|
        next unless counts.is_a?(Array)

        right, total = counts.first(2).map { |count| count.to_s.to_i }
        next unless total.to_i.between?(1, Huayu::ListeningDrill::ROUND)

        [contrast, [right.clamp(0, total), total]]
      }
      .to_h
  end
end
