# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChangelogRelease do
  def texts(**by_key) = by_key.to_h { |key, items| [key.to_s, {"items" => items}] }

  let(:complete) { Locales::STORED.to_h { |key| [key, "Line in #{key}"] } }

  describe "states" do
    it "starts as a draft without a publication time" do
      release = described_class.create!(version: "1.0", released_on: Date.new(2026, 11, 1))

      expect(release).to(be_draft)
      expect(release.published_at).to(be_nil)
    end

    it "publishes only when every interface language has an item line" do
      release = described_class.create!(
        version: "1.0",
        released_on: Date.new(2026, 11, 1),
        texts: texts(en: "Only English")
      )

      expect(release.publish).to(be(false))
      expect(release.reload).to(be_draft)
      expect(release.errors.full_messages.join).to(include("Русский", "日本語", "Bahasa Indonesia"))
      expect(release.missing_languages).to(eq(%w[ru vi de id ja]))

      release.update!(texts: texts(**complete.symbolize_keys))
      expect(release.publish).to(be(true))
      expect(release.reload).to(be_published)
      expect(release.published_at).to(be_present)
    end

    it "saves a draft with blank languages" do
      expect(described_class.new(version: "1.0", released_on: Date.current, texts: {}).save).to(be(true))
    end

    it "refuses to leave a published release empty in a language" do
      release = create(:changelog_release, :published)

      release.texts = release.texts.merge("ja" => {"items" => " \n "})

      expect(release.save).to(be(false))
      expect(release.errors.full_messages.join).to(include("日本語"))
    end

    it "returns to draft when unpublished and clears the publication time" do
      release = create(:changelog_release, :published)

      expect(release.unpublish).to(be(true))
      expect(release.reload).to(be_draft)
      expect(release.published_at).to(be_nil)
    end

    it "keeps the version while published" do
      release = create(:changelog_release, :published, version: "2.0")

      expect(release.update(version: "2.1")).to(be(false))
      expect(release.reload.version).to(eq("2.0"))
    end

    it "deletes a draft but never a published release" do
      published = create(:changelog_release, :published)
      draft = create(:changelog_release)

      expect(published.destroy).to(be(false))
      expect(draft.destroy).to(be_truthy)
      expect(described_class.pluck(:id)).to(eq([published.id]))
    end

    it "keeps the explicit state consistent in the database" do
      release = create(:changelog_release)

      expect { release.update_columns(status: "published") }.to(raise_error(ActiveRecord::StatementInvalid))
    end
  end

  describe "versions" do
    it "refuses a version that is not dotted numbers" do
      expect(build(:changelog_release, version: "v2")).not_to(be_valid)
      expect(build(:changelog_release, version: "")).not_to(be_valid)
    end

    it "refuses a version equal to another as a version" do
      create(:changelog_release, version: "1.0")

      expect(build(:changelog_release, version: "1.0.0")).not_to(be_valid)
    end

    it "orders 1.10 after 1.9" do
      releases = %w[1.9 1.10 1.2].map { |version| build(:changelog_release, version:) }

      expect(described_class.newest_first(releases).map(&:version)).to(eq(%w[1.10 1.9 1.2]))
    end
  end

  describe "texts" do
    it "reads items line by line and drops blank lines" do
      release = build(:changelog_release, texts: {"en" => {"items" => "First\r\n\n  Second  \n"}})

      release.validate

      expect(release.items("en")).to(eq(%w[First Second]))
      expect(release.items_text("en")).to(eq("First\n\n  Second"))
    end

    it "keeps Indonesian under its stored key and drops unknown languages" do
      release = build(
        :changelog_release,
        texts: {"ind" => {"items" => "Baru"}, "xx" => {"items" => "?"}, "en" => {"heading" => " ", "items" => ""}}
      )

      release.validate

      expect(release.texts).to(eq({"ind" => {"items" => "Baru"}}))
      expect(release.items("id")).to(eq(%w[Baru]))
    end

    it "has an optional heading per language" do
      release = build(
        :changelog_release,
        texts: {"ru" => {"heading" => "Полтора года мелких версий", "items" => "a"}}
      )

      expect(release.heading("ru")).to(eq("Полтора года мелких версий"))
      expect(release.heading("en")).to(be_nil)
    end
  end
end

RSpec.describe Changelog do
  subject(:changelog) { described_class.new }

  let(:user) { create(:user).tap { |member| member.update_column(:changelog_seen_version, seen) } }
  let(:seen) { nil }

  def versions(releases) = releases.map(&:version)

  before do
    create(:changelog_release, :published, version: "1.9")
    create(:changelog_release, :published, :quiet, version: "1.10")
    create(:changelog_release, :published, version: "2.0")
    create(:changelog_release, :published, :quiet, version: "2.1")
    create(:changelog_release, version: "3.0")
  end

  it "shows only published releases, newest version first" do
    expect(versions(changelog.released)).to(eq(%w[2.1 2.0 1.10 1.9]))
    expect(changelog.latest.version).to(eq("2.1"))
    expect(changelog.any?).to(be(true))
  end

  it "reads the release list once per instance" do
    changelog.announce_to?(user)

    report = count_queries do
      changelog.announce_to?(user)
      changelog.minor_news_for?(user)
      changelog.latest
    end

    expect(report.count).to(eq(0))
  end

  describe "#released" do
    it "lists every published release, newest first, with 1.10 after 1.9" do
      expect(versions(changelog.released)).to(eq(%w[2.1 2.0 1.10 1.9]))
    end
  end

  context("when the stored version is not a version") do
    let(:seen) { "garbage" }

    it "treats the user as having seen nothing" do
      expect(changelog.announce_to?(user)).to(be(true))
    end
  end

  describe "#announce_to?" do
    it "announces to a user who has seen nothing, never to a guest" do
      expect(changelog.announce_to?(user)).to(be(true))
      expect(changelog.announce_to?(nil)).to(be(false))
    end

    context("when only releases without the pop-up are unseen") do
      let(:seen) { "2.0" }

      it "stays quiet and reports minor news instead" do
        expect(changelog.announce_to?(user)).to(be(false))
        expect(changelog.minor_news_for?(user)).to(be(true))
      end
    end

    context("when a pop-up release is unseen among quiet ones") do
      let(:seen) { "1.9" }

      it "announces, and does not count it as minor news" do
        expect(changelog.announce_to?(user)).to(be(true))
        expect(changelog.minor_news_for?(user)).to(be(false))
      end
    end

    context("when everything published is seen") do
      let(:seen) { "2.1" }

      it "ignores the draft and is silent" do
        expect(changelog.announce_to?(user)).to(be(false))
        expect(changelog.minor_news_for?(user)).to(be(false))
      end

      it "announces a newly published release" do
        ChangelogRelease.find_by!(version: "3.0").publish

        expect(described_class.new.announce_to?(user)).to(be(true))
        expect(versions(described_class.new.released).first).to(eq("3.0"))
      end

      it "does not announce again when a seen release is edited" do
        release = ChangelogRelease.find_by!(version: "2.0")
        release.update!(texts: release.texts.merge("en" => {"items" => "Reworded"}))

        expect(described_class.new.announce_to?(user)).to(be(false))
      end
    end
  end

  describe "#mark_seen" do
    it "stores the latest published version and is idempotent" do
      changelog.mark_seen(user)
      expect(user.reload.changelog_seen_version).to(eq("2.1"))

      expect(described_class.new.mark_seen(user)).to(be(false))
      expect(described_class.new.announce_to?(user)).to(be(false))
    end

    it "never moves a user backwards" do
      user.update_column(:changelog_seen_version, "9.0")

      changelog.mark_seen(user)

      expect(user.reload.changelog_seen_version).to(eq("9.0"))
    end

    it "leaves the state alone when nothing is published" do
      ChangelogRelease.published.find_each(&:unpublish)

      described_class.new.mark_seen(user)

      expect(user.reload.changelog_seen_version).to(be_nil)
    end
  end

  describe "a new account" do
    it "starts at the latest published version" do
      expect(User.create!(email: "fresh@example.com", password: "password12").changelog_seen_version).to(eq("2.1"))
    end

    it "starts with nothing seen when nothing is published" do
      ChangelogRelease.published.find_each(&:unpublish)

      expect(User.create!(email: "fresh@example.com", password: "password12").changelog_seen_version).to(be_nil)
    end

    it "keeps an existing account's state when it is loaded" do
      user

      expect(User.find(user.id).changelog_seen_version).to(be_nil)
    end
  end
end
