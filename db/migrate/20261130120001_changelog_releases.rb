# frozen_string_literal: true

class ChangelogReleases < ActiveRecord::Migration[8.1]
  def change
    add_column("users", "changelog_seen_version", :string)

    create_table("changelog_releases") do |t|
      t.string("version", null: false)
      t.date("released_on", null: false)
      t.string("status", null: false, default: "draft")
      t.datetime("published_at")
      t.boolean("announce", null: false, default: true)
      t.jsonb("texts", null: false, default: {})
      t.timestamps

      t.index("version", unique: true)
      t.check_constraint("status IN ('draft', 'published')", name: "changelog_releases_status")
      t.check_constraint("(status = 'published') = (published_at IS NOT NULL)", name: "changelog_releases_published_at")
    end
  end
end
