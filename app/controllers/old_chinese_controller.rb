# frozen_string_literal: true

class OldChineseController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  before_action :lead_to_idioms, unless: -> { Locales.old_chinese? }

  def index
    @lessons = Huayu::OldChineseLessons.lessons
  end

  def show
    @lesson = Huayu::OldChineseLessons.find(params[:id])
    raise ActiveRecord::RecordNotFound if @lesson.nil?

    @previous, @next = Huayu::OldChineseLessons.neighbors(@lesson)
  end

  private

  def lead_to_idioms = redirect_to(chengyu_path)
end
