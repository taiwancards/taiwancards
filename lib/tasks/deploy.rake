# frozen_string_literal: true

namespace(:deploy) do
  desc("Import committed data sources that changed since the last boot (idempotent, no-op when unchanged)")
  task(sync: :environment) do
    report = Deploy::Sync.new.call
    puts(report)
    abort("deploy:sync FAILED [#{report.failed.join(", ")}]") if report.failed.any?
  end

  desc("Download everything the running app reads from the runtime bucket. Usage: rake deploy:hydrate")
  task(hydrate: :environment) do
    Deploy::Hydrator.new.call
  end

  desc("Fill glosses, parts of speech and register mix from the dictionary already in the database")
  task(fillers: :environment) do
    failed = Deploy::Fillers.new.call
    abort("deploy:fillers FAILED [#{failed.join(", ")}]") if failed.any?
  end

  desc("Ask Render to roll out the current commit and wait until it is live. Usage: rake deploy:release")
  task(release: :environment) do
    Render::Rollout.new.call
  rescue Render::Rollout::Stopped => e
    abort("release: #{e.message}")
  end
end
