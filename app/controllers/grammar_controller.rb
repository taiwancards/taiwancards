# frozen_string_literal: true

class GrammarController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  def index
    @levels = Huayu::GrammarLessons.levels
    @form = params[:form].presence
    @level = params[:level].to_i if @levels.key?(params[:level].to_i)
    @shown = if @form
      Huayu::GrammarLessons.for_form(@form).group_by(&:level)
    else
      @level ? @levels.slice(@level) : @levels
    end
    @progress = Huayu::GrammarProgress.new(current_user) if current_user
  end

  def show
    @lesson = Huayu::GrammarLessons.find(params[:id])
    raise ActiveRecord::RecordNotFound if @lesson.nil?

    @entries = helpers.grammar_entries_for([@lesson])
    @particles = (Zhuci::Finder.for_heads(@lesson.heads) + Zhuci::Finder.for_lesson(@lesson.slug)).uniq
    @previous, @next = Huayu::GrammarLessons.neighbors(@lesson)
    @tasks = @lesson.tasks
    @taught_in = Huayu::CourseLessons.taught_grammar(@lesson.slug)
  end
end
