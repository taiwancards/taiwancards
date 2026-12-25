# frozen_string_literal: true

module ContentCache
  TTL = 12.hours
  PROCESS_TTL = 5.minutes
  PROCESS_ENTRIES = 512

  module_function

  def fetch(*key, &)
    process.fetch(id_of(key)) { fetch_large(*key, &) }
  end

  def fetch_large(*key, &) = Rails.cache.fetch(id_of(key), expires_in: TTL, &)

  def id_of(key) = key.flatten.compact.join("/")

  def clear
    Rails.cache.clear
    process.clear
  end

  def process
    @process ||= ProcessCache.new(ttl: PROCESS_TTL, limit: PROCESS_ENTRIES)
  end
end
