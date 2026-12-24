# frozen_string_literal: true

class CalligraphyController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  before_action(-> { Huayu::CalligraphyCheck.warn_once }) if Rails.env.local?

  def show
    @blocks = calligraphy.blocks("path")
    @tools = calligraphy.tools
    @steps = calligraphy.path
  end

  def tools
    @blocks = calligraphy.blocks("tools")
    @tools = calligraphy.tools
  end

  def brush
    @blocks = calligraphy.blocks("materials")
    @size_rule = calligraphy.size_rule
  end

  def hand
    @pen = calligraphy.blocks("hand", "pen")
    @brush = calligraphy.blocks("hand", "brush")
  end

  def strokes
    @blocks = calligraphy.blocks("strokes", "head")
    @strokes = calligraphy.strokes
    @videos = calligraphy.strokes_in_videos
  end

  def structure
    @rules = calligraphy.rules
  end

  def scripts
    @blocks = calligraphy.blocks("scripts", "overview")
    @scripts = calligraphy.listed_scripts.map { |id| calligraphy.script(id) }
  end

  def script
    @script = calligraphy.script(params[:script])
    @works = calligraphy.works(script: @script.id)
  end

  def works
    @scripts = calligraphy.works.map(&:script).uniq.sort_by { |id| Huayu::Calligraphy::SCRIPTS.index(id) }
    @chosen = params[:script] if @scripts.include?(params[:script])
    @works = calligraphy.works(script: @chosen)
  end

  def videos
    @topics = calligraphy.videos.group_by(&:topic).slice(*Huayu::Calligraphy::TOPICS)
  end

  def check
    @blocks = calligraphy.blocks("check")
    @groups = calligraphy.groups
  end

  def words
    @groups = calligraphy.term_groups
    @words = Huayu::CalligraphyWords.new(@groups.flat_map(&:terms)).call
  end

  def taiwan
    @blocks = calligraphy.blocks("taiwan")
    @places = calligraphy.places
  end

  private

  def calligraphy = Huayu::Calligraphy
end
