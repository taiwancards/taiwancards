# frozen_string_literal: true

class MistakesController < ApplicationController
  def index
    @cards = Study::MistakeBook.new(current_user)
    @tasks = Study::TaskMistakes.new(current_user)
  end
end
