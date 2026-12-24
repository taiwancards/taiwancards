# frozen_string_literal: true

module Deploy
  module EdgeRefresh
    DELAY = 90
    HOST_MARKERS = %w[RENDER KAMAL_VERSION].freeze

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

    def due? = Rails.env.production? && hosted? && DerivedCaches.edge_configured?

    def hosted? = HOST_MARKERS.any? { |name| ENV[name].present? }
  end
end
