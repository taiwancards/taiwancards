# frozen_string_literal: true

class ScanRereadJob < ApplicationJob
  def perform = Scans::Reread.run
end
