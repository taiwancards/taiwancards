# frozen_string_literal: true

require "zip"
require "tmpdir"
require "open-uri"

module Fonts
  class KaiBuilder
    MEMBER = "TW-Kai-98_1.ttf"
    FAMILY = "TW Kai"
    MARK_FAMILY = "TW Kai Mark"
    MARK = "楷"
    PREFIX = "tw-kai"
    FACES_FILE = Rails.root.join("app/assets/stylesheets/kai_faces.css")

    def initialize(workspace)
      @workspace = workspace
      @slicer = Slicer.new(workspace)
    end

    def prepare_python = @slicer.prepare_python

    def call(python:, directory:)
      archive = @workspace.join("kai.zip")
      source = Sources.url("CNS11643_KAI_FONT_URL")
      puts("fonts:kai downloading #{source}")
      archive.binwrite(URI.parse(source).open("User-Agent" => FontAssets::USER_AGENT, &:read))

      ttf = extract(archive)
      raise "#{MEMBER} missing from the archive" if ttf.nil?

      plan = @slicer.plan
      puts(
        "fonts:kai #{plan.first.size} codepoints in the core face, #{plan.last.sum(&:size)} in #{plan.last.size} slices"
      )

      FileUtils.mkdir_p(directory)
      FileUtils.rm_f(directory.glob("#{PREFIX}-*.woff2"))
      faces = @slicer.slice(python:, ttf:, plan:, prefix: PREFIX, directory:)
      mark = @slicer.mark(python:, ttf:, character: MARK)

      write_faces(faces, mark)
      report(directory)
    end

    private

    def extract(archive)
      Zip::File.open(archive) do |zip|
        entry = zip.find { |candidate| File.basename(candidate.name) == MEMBER }
        next nil if entry.nil?

        destination = @workspace.join(MEMBER)
        destination.binwrite(entry.get_input_stream(&:read))
        destination
      end
    end

    def write_faces(faces, mark)
      css = faces.map { |file, points|
        @slicer.face(family: FAMILY, weight: 400, source: "#{FontAssets::MOUNT}/#{file}", points:)
      }
      css << @slicer.face(family: MARK_FAMILY, weight: 400, source: mark, points: [MARK.ord])
      FACES_FILE.write(css.join("\n"))
    end

    def report(directory)
      core = directory.glob(FontAssets::KAI_CORE).sum(&:size)
      slices = directory.glob(FontAssets::KAI_SLICES).sum(&:size)
      puts("fonts:kai core face #{(core / 1024.0).round} KB, slices #{(slices / 1024.0 / 1024).round(2)} MB in total")
      puts("fonts:kai faces written to #{FACES_FILE.relative_path_from(Rails.root)}")
    end
  end
end
