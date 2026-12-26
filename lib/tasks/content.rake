# frozen_string_literal: true

namespace(:content) do
  desc("Bring the local mirror to the production content and snapshot it")
  task(refresh: :environment) do
    Deploy::ContentPush.from_env.refresh
  end

  desc("Say whether the mirror and production agree on the content tables: same, ahead, stale or conflict")
  task(schema: :environment) do
    puts(Deploy::SchemaGap.from_env)
  end

  desc("Show what a push would change in production, without touching it")
  task(plan: :environment) do
    push = Deploy::ContentPush.from_env
    report = push.plan(cascade: Deploy::ContentPush.cascade?)
    review = push.review(report)
    push.print(report, review)
    if review.suspicious? && !Deploy::ContentPush.accepted?
      puts("\nstopped, production was not changed. Once the changes are confirmed as right: ACCEPT=yes just ship")
      exit(1)
    end
  rescue Deploy::ContentPush::Refused => e
    abort("plan refused: #{e.message}")
  end

  desc("Push the mirror content to production in one verified transaction")
  task(push: :environment) do
    Deploy::ContentPush.from_env.push(cascade: Deploy::ContentPush.cascade?)
  rescue Deploy::ContentPush::Refused, Deploy::ContentDiff::Mismatch => e
    abort("push refused: #{e.message}")
  end

  desc("Refresh the derived caches and the edge after a push; run against the production database")
  task(finish: :environment) do
    Deploy::DerivedCaches.refresh
    if Deploy::DerivedCaches.edge_configured?
      Deploy::DerivedCaches.purge_edge
      puts("finish: caches rebuilt, edge purged")
    else
      puts("finish: caches rebuilt, edge purge unconfigured")
    end
  end
end
