# frozen_string_literal: true

class OfflineController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable only: %i[show browse fallback]
  skip_after_action :verify_same_origin_request, only: :worker

  WORKER = Rails.root.join("app/javascript/service_worker.js")
  RELEASE_SLOT = "§RELEASE§"

  def show
  end

  def browse
  end

  def fallback
    render(layout: false)
  end

  def worker
    expires_in(0, public: true, must_revalidate: true)
    render(plain: WORKER.read.sub(RELEASE_SLOT) { AppRelease.id }, content_type: "text/javascript")
  end
end
