# frozen_string_literal: true

module Deploy
  module EdgeRefresh
    DELAY = 90

    module_function

    def later(delay: DELAY)
      return nil unless due?

      Thread.new do
        sleep(delay)
        call
      end
    end

    def call
      purged = DerivedCaches.purge_edge
      Rails
        .logger
        .info(
          "edge refresh #{AppRelease.id}: #{purged ? "purged #{DerivedCaches.app_host || "everything"}" : "refused"}"
        )
      purged
    end

    def due? = Rails.env.production? && ENV["RENDER"].present? && DerivedCaches.edge_configured?
  end
end
