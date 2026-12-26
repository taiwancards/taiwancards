# frozen_string_literal: true

class ScanWatchJob < ApplicationJob
  def perform
    Scan.purge_expired
    Scans::Credentials.watch
  rescue StandardError => e
    Rails.logger.error("scan key watch failed: #{e.class.name}")
  end
end
