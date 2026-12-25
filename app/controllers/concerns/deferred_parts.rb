# frozen_string_literal: true

module DeferredParts
  extend ActiveSupport::Concern

  included do
    class_attribute(:deferred_actions, default: [])
  end

  class_methods do
    def deferred_parts(*actions)
      self.deferred_actions = actions.map(&:to_s)
      skip_after_action(:track_activity, only: actions)
    end
  end

  private

  def turbo_frame_request? = deferred_actions.exclude?(action_name) && super

  def render_part(id, markup)
    response.headers["X-Robots-Tag"] = "noindex"
    render(html: helpers.turbo_frame_tag(id) { markup })
  end
end
