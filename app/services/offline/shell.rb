# frozen_string_literal: true

module Offline
  class Shell
    TITLE_SLOT = "§TITLE§"
    MAIN_SLOT = "§MAIN§"
    CSS_SLOT = "§CSS§"
    JS_SLOT = "§JS§"

    STYLESHEET = /<link[^>]*rel="stylesheet"[^>]*>/
    IMPORTMAP = %r{<script type="importmap"[^>]*>.*?</script>}m
    MODULEPRELOAD = /<link rel="modulepreload"[^>]*>/
    MODULE_SCRIPT = %r{<script type="module"[^>]*>.*?</script>}m
    DISCARDED = [
      /<meta name="csrf-(param|token)"[^>]*>/,
      /<meta name="csp-nonce"[^>]*>/,
      /<link[^>]*rel="canonical"[^>]*>/,
      /<link[^>]*rel="alternate"[^>]*>/,
      /<meta[^>]*property="og:url"[^>]*>/
    ].freeze

    def initialize(html)
      @html = html.to_s
    end

    def call
      return nil if @html[Fragment::MAIN].nil?

      {"s" => template}
    end

    private

    def template
      html = @html.dup
      DISCARDED.each { |pattern| html = html.gsub(pattern, "") }
      html = swap_assets(html)
      html = html.sub(Fragment::TITLE) { "<title>#{TITLE_SLOT}</title>" }
      html.sub(Fragment::MAIN) { "<main#{Regexp.last_match(1)}>#{MAIN_SLOT}</main>" }
    end

    def swap_assets(html)
      html = html.sub(STYLESHEET, CSS_SLOT).gsub(STYLESHEET, "")
      html = html.sub(IMPORTMAP, JS_SLOT).gsub(IMPORTMAP, "")
      html.gsub(MODULEPRELOAD, "").gsub(MODULE_SCRIPT, "").gsub(Fragment::NONCE, "")
    end
  end
end
