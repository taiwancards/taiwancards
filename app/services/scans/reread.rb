# frozen_string_literal: true

module Scans
  class Reread
    KEY = "scan_reread"
    BATCH = 200
    STALE_AFTER = 2.hours

    Status = Data.define(:started_at, :finished_at, :scans) do
      def state
        return :idle if started_at.nil?
        return :finished if finished_at && finished_at >= started_at
        return :interrupted if started_at < STALE_AFTER.ago

        :running
      end

      def running? = state == :running
    end

    def self.status
      data = Setting.instance.data.fetch(KEY, {})
      Status.new(
        started_at: time(data["started_at"]),
        finished_at: time(data["finished_at"]),
        scans: data["scans"]
      )
    end

    def self.start!
      return false if status.running?

      write("started_at" => Time.current.iso8601(3))
      ScanRereadJob.perform_later
      true
    end

    def self.run
      reader = Terms.new
      count = 0
      Scan.readable.find_each(batch_size: BATCH) do |scan|
        scan.analyze!(reader)
        count += 1
      rescue StandardError => error
        Rails.logger.error("scan #{scan.id} re-read failed: #{error.class.name}")
      end

      write("finished_at" => Time.current.iso8601(3), "scans" => count)
      count
    end

    def self.write(values)
      setting = Setting.instance.reload
      setting.update!(data: setting.data.merge(KEY => setting.data.fetch(KEY, {}).merge(values)))
    end

    def self.time(value) = value.presence && Time.zone.parse(value)

    private_class_method :write, :time
  end
end
