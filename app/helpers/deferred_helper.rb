# frozen_string_literal: true

module DeferredHelper
  def deferred_part(id, page:, part:, label:, ready: false, &)
    return capture(&) if ready || Offline.rendering?

    turbo_frame_tag(id, src: part, loading: "lazy", target: "_top", class: "block") do
      link_to(label, page, class: "inline-flex min-h-11 items-center px-3 text-sm text-primary hover:underline")
    end
  end
end
