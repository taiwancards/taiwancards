# frozen_string_literal: true

require "open-uri"

namespace(:fonts) do
  desc("Download the self-hosted webfonts listed in fonts.json into the font directory")
  task(install: :environment) do
    started = Time.current
    source = AppData.path("fonts.json")
    next puts("fonts: #{source} is missing, skipping") unless source.exist?

    manifest = JSON.parse(source.read)
    directory = FontAssets.directory
    FileUtils.mkdir_p(directory)

    missing = manifest.reject { |name, _| complete?(directory.join(name)) }
    next puts("fonts: #{manifest.size} present, nothing to download (#{elapsed(started)})") if missing.empty?

    failed = fetch_all(missing, directory)
    puts(
      "fonts: #{manifest.size} declared, #{missing.size - failed.size} downloaded, " \
        "#{failed.size} failed, in #{directory} (#{elapsed(started)})"
    )
    warn("fonts: first failure — #{failed.first}") if failed.any?
  end

  desc("Build one font of config/han_fonts.yml by its id: its files, its stylesheet and its sample")
  task(:build, [:id] => :environment) do |_task, arguments|
    started = Time.current
    build_font(arguments[:id], &:call)
    puts("fonts:build finished in #{elapsed(started)}")
  end

  desc("Rebuild only the sample of one font of config/han_fonts.yml")
  task(:sample, [:id] => :environment) { |_task, arguments| build_font(arguments[:id], &:sample) }
end

def build_font(id)
  typeface = Fonts::Registry.find(id)
  abort("fonts: unknown id #{id.inspect}, known: #{Fonts::Registry.ids.join(", ")}") if typeface.nil?

  Dir.mktmpdir { |workspace| yield(Fonts::Builder.new(typeface, workspace: Pathname.new(workspace))) }
end

def complete?(path)
  path.exist? && path.size.positive?
end

def elapsed(started)
  "#{(Time.current - started).round(2)}s"
end

def fetch_all(entries, directory)
  queue = Queue.new
  entries.each { |pair| queue << pair }
  failed = Queue.new

  workers = Array.new([8, entries.size].min) do
    Thread.new do
      while (name, url = begin
        queue.pop(true)
      rescue StandardError
        nil
      end)
        reason = fetch_one(name, url, directory)
        failed << "#{name}: #{reason}" if reason
      end
    end
  end

  workers.each(&:join)
  Array.new(failed.size) { failed.pop }
end

def fetch_one(name, url, directory)
  target = directory.join(name)
  partial = directory.join("#{name}.part")
  partial.binwrite(
    URI.parse(url).open("User-Agent" => FontAssets::USER_AGENT, :open_timeout => 10, :read_timeout => 30, &:read)
  )
  FileUtils.mv(partial, target)
  nil
rescue StandardError => e
  FileUtils.rm_f(partial)
  "#{e.class}: #{e.message}"
end
