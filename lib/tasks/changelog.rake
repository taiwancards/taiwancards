# frozen_string_literal: true

namespace(:changelog) do
  desc("Publish the releases of db/changelog/history.yml that are not in the table yet and add its links to the stored ones; a release worded differently is left alone. REWRITE=5.0,4.0 replaces the wording of the named ones; DRAFTS=1 saves new ones as drafts")
  task(backfill: :environment) do
    publish = ENV["DRAFTS"].blank?
    result = ChangelogBackfill.new(publish:, rewrite: ENV["REWRITE"].to_s.split(",")).call

    outcome = publish ? "published" : "saved as drafts"
    puts("changelog: #{result.created.size} #{outcome}: #{result.created.join(", ").presence || "none"}")
    puts("changelog: links added to #{result.linked.join(", ")}") if result.linked.any?
    puts("changelog: reworded #{result.rewritten.join(", ")}") if result.rewritten.any?
    if result.skipped.any?
      puts("changelog: #{result.skipped.size} already in the table, left alone: #{result.skipped.join(", ")}")
    end
    next if result.linked.empty? && result.rewritten.empty? && !(publish && result.created.any?)

    if !Render::Cloudflare.configured?
      puts("changelog: edge purge unconfigured")
    elsif ChangelogEdge.new(base: ENV.fetch("APP_URL", nil)).purge
      puts("changelog: edge purged")
    else
      puts("changelog: the edge refused the purge, purge /changelog in Cloudflare by hand")
    end
  rescue ActiveRecord::RecordInvalid => e
    abort("changelog: nothing written, #{e.record.version}: #{e.record.errors.full_messages.to_sentence}")
  end
end
