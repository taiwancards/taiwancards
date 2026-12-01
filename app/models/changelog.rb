# frozen_string_literal: true

class Changelog
  Entry = Data.define(:id, :version, :announce) do
    def gem_version = Gem::Version.new(version)
  end

  def self.current = Current.changelog ||= new

  def released = @released ||= ChangelogRelease.newest_first(ChangelogRelease.published.to_a)

  def any? = entries.any?

  def latest = entries.first

  def announce_to?(user) = !user.nil? && unseen_entries(user).any?(&:announce)

  def minor_news_for?(user)
    return false if user.nil?

    unseen = unseen_entries(user)
    unseen.any? && unseen.none?(&:announce)
  end

  def mark_seen(user, up_to: nil)
    newest = shown_entry(up_to) || latest
    return false if user.nil? || newest.nil?

    seen = seen_version(user)
    return false if seen && seen >= newest.gem_version

    user.update_column(:changelog_seen_version, newest.version)
  end

  private

  def entries
    @entries ||= begin
      rows = @released&.map { |release| [release.id, release.version, release.announce] } ||
        ChangelogRelease.published.pluck(:id, :version, :announce)
      ChangelogRelease.newest_first(rows.map { |row| Entry.new(*row) })
    end
  end

  def shown_entry(version)
    return nil if version.blank? || !Gem::Version.correct?(version.to_s)

    wanted = Gem::Version.new(version.to_s)
    entries.find { |entry| entry.gem_version == wanted }
  end

  def unseen_entries(user)
    seen = seen_version(user)
    entries.select { |entry| seen.nil? || entry.gem_version > seen }
  end

  def seen_version(user)
    stored = user&.changelog_seen_version.to_s
    stored.present? && Gem::Version.correct?(stored) ? Gem::Version.new(stored) : nil
  end
end
