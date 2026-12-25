# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChangelogBackfill do
  let(:versions) { %w[0.1 0.5 1.0 2.0 3.0 4.0 5.0 6.0] }

  describe "the history file" do
    let(:rows) { described_class.new.rows }

    it "writes every release in every interface language with the same number of lines" do
      expect(rows.map { |row| row.fetch("version") }).to(match_array(versions))

      rows.each do |row|
        texts = row.fetch("texts")
        counts = Locales::STORED.map { |key| texts.fetch(key).fetch("items").lines.count }

        expect(texts.keys).to(match_array(Locales::STORED), row.fetch("version"))
        expect(counts.uniq.size).to(eq(1), "#{row.fetch("version")}: #{counts.inspect}")
        expect(counts.first).to(be_positive)
      end
    end

    it "gives a heading in every language or in none" do
      rows.each do |row|
        headed = row.fetch("texts").values.count { |text| text["heading"].present? }

        expect([0, Locales::STORED.size]).to(include(headed), row.fetch("version"))
      end
    end

    it "opens the dialog for the newest release only" do
      announced = rows.select { |row| row.fetch("announce") }.map { |row| row.fetch("version") }

      expect(announced).to(eq(["6.0"]))
    end

    it "links the same existing pages in every language" do
      rows.each do |row|
        paths = Locales::STORED.map do |key|
          row
            .dig("texts", key, "items")
            .lines
            .flat_map { |line| ChangelogItem.new(line).parts.filter_map(&:path) }
            .sort
        end

        expect(paths.uniq.size).to(eq(1), row.fetch("version"))
        paths.first.each do |path|
          address = path[/\A[^#?]+/].split("/").map { |part| ERB::Util.url_encode(part) }.join("/")
          expect(Rails.application.routes.recognize_path("/en#{address}")).to(include(:controller), path)
        end
      end
    end
  end

  describe "#call" do
    it "publishes the whole history and announces it to an account that has seen nothing" do
      user = create(:user)

      result = described_class.new.call

      expect(result.created).to(eq(versions))
      expect(result.skipped).to(be_empty)
      expect(ChangelogRelease.published.count).to(eq(versions.size))
      expect(ChangelogRelease.all).to(all(be_complete))
      expect(Changelog.new.released.map(&:version)).to(eq(versions.reverse))
      expect(Changelog.new.announce_to?(user)).to(be(true))
    end

    it "keeps the heading of the block that has no version line" do
      described_class.new.call

      block = ChangelogRelease.find_by!(version: "0.5")
      expect(Locales::ALL.map { |code| block.heading(code) }).to(all(be_present))
      expect(ChangelogRelease.find_by!(version: "5.0").heading("ru")).to(be_nil)
    end

    it "changes nothing when run again" do
      described_class.new.call
      stamps = ChangelogRelease.order(:id).pluck(:id, :updated_at)

      result = described_class.new.call

      expect(result.created).to(be_empty)
      expect(result.skipped).to(eq(versions))
      expect(ChangelogRelease.order(:id).pluck(:id, :updated_at)).to(eq(stamps))
    end

    it "leaves a release that is already in the table as it is" do
      mine = create(:changelog_release, version: "5", texts: {"en" => {"items" => "Written by hand"}})

      result = described_class.new.call

      expect(result.skipped).to(eq(["5.0"]))
      expect(mine.reload).to(be_draft)
      expect(mine.items("en")).to(eq(["Written by hand"]))
      expect(ChangelogRelease.count).to(eq(versions.size))
    end

    it "adds the links of the file to a stored release with the same words and keeps everything else about it" do
      described_class.new.call
      release = ChangelogRelease.find_by!(version: "4.0")
      bare = release.texts.transform_values { |fields|
        fields.merge("items" => fields["items"].gsub(/\[([^\]]+)\]\([^)]+\)/, "\\1"))
      }
      release.update!(texts: bare)
      before = release.reload.attributes.except("texts", "updated_at")

      result = described_class.new.call

      expect(result.linked).to(eq(["4.0"]))
      expect(result.created).to(be_empty)
      expect(release.reload.items("en")).to(include(a_string_including("](/practice/dictation)")))
      expect(release.attributes.except("texts", "updated_at")).to(eq(before))
    end

    it "replaces the wording only of the releases it was told to rewrite" do
      described_class.new.call
      old = {"en" => {"items" => "Old words"}}
      releases = %w[4.0 5.0].map { |version| ChangelogRelease.find_by!(version:) }
      releases.each { |release| release.update_columns(texts: old) }

      result = described_class.new(rewrite: ["5.0"]).call

      expect(result.rewritten).to(eq(["5.0"]))
      expect(result.skipped).to(include("4.0"))
      expect(releases.map { |release| release.reload.texts == old }).to(eq([true, false]))
      expect(described_class.new(rewrite: ["5.0"]).call.rewritten).to(be_empty)
    end

    it "saves drafts when asked not to publish" do
      result = described_class.new(publish: false).call

      expect(result.created).to(eq(versions))
      expect(ChangelogRelease.published).to(be_empty)
      expect(ChangelogRelease.draft.count).to(eq(versions.size))
    end

    it "publishes nothing when one release cannot be published" do
      path = Rails.root.join("tmp/changelog_backfill_spec.yml")
      rows = described_class.new.rows
      rows.first.fetch("texts").fetch("ja")["items"] = ""
      path.write(rows.to_yaml)

      expect { described_class.new(path:).call }.to(raise_error(ActiveRecord::RecordInvalid))
      expect(ChangelogRelease.count).to(eq(0))
    ensure
      path.delete if path.exist?
    end
  end
end
