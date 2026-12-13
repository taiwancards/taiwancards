# frozen_string_literal: true

class ResearchController < ApplicationController
  include ResearchVisit

  layout "research"

  content_security_policy do |policy|
    policy.script_src(*policy.directives["script-src"], Research::Turnstile::ORIGIN)
    policy.frame_src(:self, Research::Turnstile::ORIGIN)
  end

  def show
    @edition = edition
    @copy = Research::Copy.for(@edition)
    @site_key = Research::Turnstile.site_key if Research::Turnstile.configured?
  end
end
