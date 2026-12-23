# frozen_string_literal: true

namespace(:exams) do
  desc(
    "Bring in the official TOCFL practice sets, their sound and the speaking tasks. Usage: rake exams:import[folder]"
  )
  task(:import, [:folder] => :environment) do |_, args|
    folder = Pathname(args[:folder].to_s)
    abort("exams: name the folder that holds bundles/, media/ and the indexes") unless folder.join("bundles").directory?

    report = Huayu::TocflSetImporter.new(kit: folder).call
    report.removed.each { |path| puts("  removed #{path}") }
    puts("exams: #{report.sets} set(s), #{report.questions} question(s), #{report.clips} clip(s)")
  rescue Huayu::TocflSetImporter::Broken => error
    abort("exams: nothing imported\n#{error.message}")
  end

  desc("Summarize the TOCFL paper bundles into data/huayu/tocfl_bundles.json for the exam hall")
  task(bundles: :environment) do
    source = Huayu::TocflBundles.source_root
    abort("exams: no bundles under #{source}") unless source.directory?

    bundles = Huayu::TocflBundles.write!(source:)
    bundles.each { |slug, row| puts(format("  %-24s %s  %2d questions", slug, row["digest"], row["count"].to_i)) }

    conflicts = Huayu::TocflBundles.key_conflicts(source:)
    missing = Huayu::TocflBundles.missing_audio(source:) + Huayu::TocflBundles.missing_papers(source:)
    conflicts.each { |line| warn("  key differs: #{line}") }
    missing.each { |line| warn("  file missing: #{line}") }

    puts("exams: #{bundles.size} bundle(s) written to #{AppData.target_path(Huayu::TocflBundles::MANIFEST_PATH)}")
    abort("exams: #{conflicts.size} key conflict(s), #{missing.size} missing file(s)") if conflicts.any? || missing.any?
  end
end
