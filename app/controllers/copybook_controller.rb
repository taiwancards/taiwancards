# frozen_string_literal: true

class CopybookController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  def show
    @groups = Huayu::StrokeGuide.groups
  end
end
