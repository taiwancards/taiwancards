# frozen_string_literal: true

module Scans
  class Panel
    attr_reader :allowance, :pause

    delegate :limited?, :remaining, :none_left?, to: :allowance
    delegate :label, to: :allowance, prefix: :remaining

    def initialize(user)
      @allowance = Allowance.new(user)
      @pause = ScanPause.current
      @usable = Settings.usable?
    end

    def open? = @usable && pause.nil?

    def closed_reason
      return "unavailable" unless @usable

      "paused" if pause
    end
  end
end
