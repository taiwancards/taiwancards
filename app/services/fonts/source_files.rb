# frozen_string_literal: true

require "open-uri"
require "zip"

module Fonts
  class SourceFiles
    def self.directory
      Pathname.new(ENV.fetch("FONT_SOURCE_DIR", Rails.root.join("tmp/font_sources").to_s))
    end

    def initialize(typeface, workspace)
      @typeface = typeface
      @workspace = workspace
      @directory = self.class.directory.join(typeface.id)
    end

    def call
      archive = @typeface.archive && obtain(@typeface.archive)
      @typeface.files.transform_values { |name| archive ? extract(archive, name) : obtain(name) }
    end

    private

    def obtain(name)
      path = @directory.join(name)
      return path if path.exist?
      raise "#{path} is missing" if @typeface.download.nil?

      url = Sources.url(@typeface.download)
      puts("fonts: downloading #{url}")
      @directory.mkpath
      partial = @directory.join("#{name}.part")
      partial.binwrite(URI.parse(url).open("User-Agent" => FontAssets::USER_AGENT, &:read))
      FileUtils.mv(partial, path)
      path
    end

    def extract(archive, pattern)
      Zip::File.open(archive) do |zip|
        entry = zip.find { |candidate| File.fnmatch?(pattern, File.basename(candidate.name.b)) }
        raise "#{pattern} is missing from #{archive}" if entry.nil?

        target = @workspace.join("source-#{Digest::SHA256.hexdigest(pattern)[0, 8]}#{File.extname(entry.name.b)}")
        target.binwrite(entry.get_input_stream(&:read))
        target
      end
    end
  end
end
