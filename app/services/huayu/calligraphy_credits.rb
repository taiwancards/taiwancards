# frozen_string_literal: true

module Huayu
  class CalligraphyCredits
    UNSTATED = "nothing stated"
    CHANGES = %w[rotated cropped reduced].freeze

    Item = Data.define(:id, :title, :url, :changes)
    Group = Data.define(:holder, :terms, :terms_url, :items)

    def initialize(works: Calligraphy::DATA["works"].value, downloads: Calligraphy::DATA["downloads"].value)
      @works = works.select { |row| row["decision"] == "taken" && row["file"].present? }
      @downloads = downloads.select { |row| row["decision"] == "taken" && hosted?(row) }
    end

    def groups
      [*@works, *@downloads].group_by { |row| [holder(row), terms(row), row["license_url"]] }.map do |key, rows|
        Group.new(holder: key[0], terms: key[1], terms_url: key[2], items: rows.map { |row| item(row) })
      end
    end

    private

    def hosted?(row) = Array(row["files"]).any? { |file| file["file"].present? }

    def holder(row)
      row["credit"].presence || row.values_at("author", "holder", "institution").compact_blank.uniq.join(" · ")
    end

    def terms(row)
      row["license"].presence || (row["rights_words"] unless row["rights_words"].to_s.start_with?(UNSTATED))
    end

    def item(row)
      Item.new(
        id: row["id"],
        title: row["title"],
        url: row["source_url"] || row["url"],
        changes: CHANGES & Array(row["changes"])
      )
    end
  end
end
