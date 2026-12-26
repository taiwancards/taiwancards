# frozen_string_literal: true

namespace(:sheets) do
  desc("Print the level character tables into storage/sheets as PDF files; LEVELS, LOCALES, WORKERS and FORCE narrow or repeat the run")
  task(build: :environment) do
    ENV["ASSETS_BASE_URL"] = ""
    levels = ENV["LEVELS"].present? ? ENV["LEVELS"].split(",").map(&:to_i) : Huayu::CharacterSheet.levels
    locales = ENV["LOCALES"].present? ? ENV["LOCALES"].split(",") : Locales::ALL
    unknown = (levels - Huayu::CharacterSheet.levels) + (locales - Locales::ALL)
    abort("sheets: unknown #{unknown.join(", ")}") if unknown.any?

    rows = Huayu::CharacterSheetPdfBuilder.new(
      levels:,
      locales:,
      workers: ENV.fetch("WORKERS", 4).to_i,
      force: ENV["FORCE"].present?
    ).call
    files = rows.values.flat_map(&:values).flat_map(&:values)
    puts("sheets: #{files.size} files, #{files.sum { |row| row["pages"] }} pages, #{files.sum { |row|
      row["bytes"]
    } / 1_048_576} MB")
    puts("sheets: upload with bin/distribute assets")
  rescue Huayu::CharacterSheetPdfBuilder::Refused, Print::HeadlessShell::Failed => e
    abort("sheets: #{e.message}")
  end
end
