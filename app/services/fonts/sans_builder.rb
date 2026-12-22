# frozen_string_literal: true

module Fonts
  class SansBuilder
    FAMILY = "Taipei Sans TC"
    MARK_FAMILY = "Taipei Sans TC Mark"
    MARK = "黑"
    WEIGHTS = {400 => "TaipeiSansTCBeta-Regular.ttf", 700 => "TaipeiSansTCBeta-Bold.ttf"}.freeze
    PREFIX = "taipei-sans"
    FACES_FILE = Rails.root.join("vendor/assets/stylesheets/sans_faces.css")
    MARK_FILE = Rails.root.join("app/assets/stylesheets/sans_mark.css")

    def self.source_directory
      Pathname.new(ENV.fetch("TAIPEI_SANS_DIR", Rails.root.join("tmp/updates_2026_12/manual/fonts").to_s))
    end

    def initialize(workspace, source: self.class.source_directory)
      @workspace = workspace
      @source = source
      @slicer = Slicer.new(workspace)
    end

    def prepare_python = @slicer.prepare_python

    def missing_sources
      WEIGHTS.values.reject { |name| @source.join(name).exist? }
    end

    def call(python:, directory:)
      plan = @slicer.plan
      puts(
        "fonts:sans #{plan.first.size} codepoints in the core face, #{plan.last.sum(&:size)} in #{plan.last.size} slices"
      )

      FileUtils.mkdir_p(directory)
      FileUtils.rm_f(directory.glob("#{PREFIX}-*.woff2"))
      faces = WEIGHTS.flat_map do |weight, name|
        @slicer
          .slice(python:, ttf: @source.join(name), plan:, prefix: "#{PREFIX}-#{weight}", directory:)
          .map { |file, points| [weight, file, points] }
      end

      mark = @slicer.mark(python:, ttf: @source.join(WEIGHTS.fetch(400)), character: MARK)

      write_faces(faces, mark)
      report(directory)
    end

    private

    def write_faces(faces, mark)
      css = faces.map { |weight, file, points|
        @slicer.face(family: FAMILY, weight:, source: "#{FontAssets::MOUNT}/#{file}", points:)
      }
      FACES_FILE.write(css.join("\n"))
      MARK_FILE.write(@slicer.face(family: MARK_FAMILY, weight: 400, source: mark, points: [MARK.ord]))
    end

    def report(directory)
      WEIGHTS.each_key do |weight|
        files = directory.glob("#{PREFIX}-#{weight}-*.woff2")
        core = files.select { |file| file.basename.to_s.include?("-core-") }.sum(&:size)
        puts(
          "fonts:sans #{weight}: core face #{(core / 1024.0).round} KB, " \
            "slices #{((files.sum(&:size) - core) / 1024.0 / 1024).round(2)} MB in total"
        )
      end

      puts("fonts:sans faces written to #{FACES_FILE.relative_path_from(Rails.root)}")
    end
  end
end
