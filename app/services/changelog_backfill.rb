# frozen_string_literal: true

class ChangelogBackfill
  PATH = Rails.root.join("db/changelog/history.yml")
  FIELDS = %w[version released_on announce texts].freeze

  Result = Data.define(:created, :linked, :rewritten, :skipped)

  def initialize(path: PATH, publish: true, rewrite: [])
    @path = Pathname(path)
    @publish = publish
    @rewrite = rewrite.map { |version| Gem::Version.new(version).canonical_segments }
  end

  def rows = @rows ||= YAML.safe_load_file(@path)

  def call
    stored = ChangelogRelease.all.index_by { |release| release.gem_version.canonical_segments }
    present, fresh = ordered.partition { |row| stored.key?(place(row)) }
    linkable, worded = present.partition { |row| only_links_differ?(stored.fetch(place(row)), row) }
    reworded, kept = worded.partition { |row| reword?(stored.fetch(place(row)), row) }

    ChangelogRelease.transaction(requires_new: true) do
      fresh.each { |row| add(row) }
      [*linkable, *reworded].each { |row| stored.fetch(place(row)).update!(texts: row.fetch("texts")) }
    end

    Result.new(
      created: versions(fresh),
      linked: versions(linkable),
      rewritten: versions(reworded),
      skipped: versions(kept)
    )
  end

  private

  def ordered = rows.sort_by { |row| gem_version(row) }

  def gem_version(row) = Gem::Version.new(row.fetch("version"))

  def place(row) = gem_version(row).canonical_segments

  def versions(list) = list.map { |row| row.fetch("version") }

  def only_links_differ?(release, row)
    written = row.fetch("texts")
    release.texts != written && plain(release.texts) == plain(written)
  end

  def reword?(release, row) = @rewrite.include?(place(row)) && release.texts != row.fetch("texts")

  def plain(texts)
    texts.transform_values do |fields|
      fields.transform_values { |text| text.lines(chomp: true).map { |line| ChangelogItem.new(line).plain } }
    end
  end

  def add(row)
    release = ChangelogRelease.new(row.slice(*FIELDS))
    saved = @publish ? release.publish : release.save
    raise ActiveRecord::RecordInvalid, release unless saved
  end
end
