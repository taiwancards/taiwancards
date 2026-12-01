# frozen_string_literal: true

namespace(:changelog) do
  desc("Publish the release history of db/changelog/history.yml; versions already in the table are left alone. DRAFTS=1 saves drafts instead")
  task(backfill: :environment) do
    publish = ENV["DRAFTS"].blank?
    result = ChangelogBackfill.new(publish:).call

    puts("changelog: #{result.created.size} #{publish ? "published" : "saved as drafts"}: #{result.created.join(", ").presence || "none"}")
    puts("changelog: #{result.skipped.size} already in the table, left alone: #{result.skipped.join(", ")}") if result.skipped.any?
    next unless publish && result.created.any?

    if !Render::Cloudflare.configured?
      puts("changelog: edge purge unconfigured")
    elsif ChangelogEdge.new(base: ENV["APP_URL"]).purge
      puts("changelog: edge purged")
    else
      puts("changelog: the edge refused the purge, purge /changelog in Cloudflare by hand")
    end
  rescue ActiveRecord::RecordInvalid => e
    abort("changelog: nothing written, #{e.record.version}: #{e.record.errors.full_messages.to_sentence}")
  end
end
