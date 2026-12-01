# frozen_string_literal: true

class ChangelogBackfill
  PATH = Rails.root.join("db/changelog/history.yml")
  FIELDS = %w[version released_on announce texts].freeze

  Result = Data.define(:created, :skipped)

  def initialize(path: PATH, publish: true)
    @path = Pathname(path)
    @publish = publish
  end

  def rows = @rows ||= YAML.safe_load_file(@path)

  def call
    taken = ChangelogRelease.all.map(&:gem_version)
    present, fresh = ordered.partition { |row| taken.include?(gem_version(row)) }

    ChangelogRelease.transaction(requires_new: true) { fresh.each { |row| add(row) } }
    Result.new(created: versions(fresh), skipped: versions(present))
  end

  private

  def ordered = rows.sort_by { |row| gem_version(row) }

  def gem_version(row) = Gem::Version.new(row.fetch("version"))

  def versions(list) = list.map { |row| row.fetch("version") }

  def add(row)
    release = ChangelogRelease.new(row.slice(*FIELDS))
    saved = @publish ? release.publish : release.save
    raise ActiveRecord::RecordInvalid, release unless saved
  end
end
