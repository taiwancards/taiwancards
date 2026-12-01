# frozen_string_literal: true

namespace(:huayu) do
  desc("Convert the Ministry of Education stroke-order data into the hanzi-writer file the app reads")
  task(build_strokes: :environment) do
    source = Huayu::StrokeBuild::SOURCE
    abort("strokes: no source under #{source}") unless source.directory?

    target = AppData.target_path(Huayu::StrokeBuild::TARGET)
    result = Huayu::StrokeBuild.new(source:, target:).call
    Huayu::StrokeData.reset!

    puts("strokes: #{result.written} written, #{result.skipped} skipped to #{target}")
  end

  desc("Build the handwriting recognition data from the Ministry stroke file with the recognizer's own analysis (needs bun)")
  task(build_handwriting: :environment) do
    source = Huayu::HandwritingBuild::SOURCE
    abort("handwriting: build the strokes first with rails huayu:build_strokes") unless source.exist?

    target = SharedAssets.directory("json").join(Huayu::HandwritingBuild::TARGET)
    result = Huayu::HandwritingBuild.new(source:, target:).call
    SharedAssets.forget_stamps!

    puts("handwriting: #{result.characters} characters, #{result.substrokes} substrokes to #{target}")
    puts("handwriting: upload with bin/distribute assets")
  end

  desc("Write the taiwan-strokes package (per-character files, bulk JSONL, index in the Ministry's order) into TARGET, default ../taiwan-strokes")
  task(:release_strokes, [:target] => :environment) do |_task, args|
    abort("strokes: build first with rails huayu:build_strokes") unless Huayu::StrokeData.available?
    abort("strokes: no Ministry list at #{Huayu::StrokeBuild::LIST}") unless Huayu::StrokeBuild::LIST.file?

    target = Pathname(args[:target].presence || Rails.root.join("../taiwan-strokes")).expand_path
    result = Huayu::StrokeRelease.new(target:).call

    puts("taiwan-strokes: #{result.characters} characters, #{result.removed} stale files removed, in #{target}")
  rescue Huayu::StrokeRelease::Mismatch => e
    abort("taiwan-strokes: #{e.message}")
  end
end
