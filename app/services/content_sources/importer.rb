# frozen_string_literal: true

module ContentSources
  class Importer
    PATH = AppData.path("content_sources.json")

    def initialize(path: PATH)
      @path = Pathname(path)
    end

    def call
      listed = entries.map { |entry| upsert(entry).slug }
      prune(listed)
      ContentSource.count
    end

    private

    def entries
      JSON.parse(@path.read)
    end

    def upsert(entry)
      source = ContentSource.find_or_initialize_by(slug: entry.fetch("slug"))
      source.assign_attributes(entry.except("slug", "enabled", "enabled_for_admins"))
      source.enabled = entry.fetch("enabled", entry.fetch("license_commercial", false)) if source.new_record?
      source.enabled_for_admins = true if source.new_record?
      source.save!
      source
    end

    def prune(listed)
      ContentSource.where.not(slug: listed).reject { |source| referenced?(source) }.each(&:destroy!)
    end

    def referenced?(source)
      [LexemeContentSource, LexemeSense, SenseExample].any? { |model| model.exists?(content_source_id: source.id) }
    end
  end
end
