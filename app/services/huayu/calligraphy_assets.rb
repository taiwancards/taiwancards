# frozen_string_literal: true

require "open3"

module Huayu
  class CalligraphyAssets
    LONG_SIDE = 1600
    REDUCED = ".webp"
    SAVE = "[Q=88,keep=icc]"
    IMAGES = %w[.jpg .png .webp].freeze
    DOCUMENTS = %w[.pdf].freeze
    ID = /\A[a-z0-9_-]+\z/
    HOSTED = /\A[a-z0-9_-]+-\h{8}\.(?:jpg|png|webp|pdf)\z/
    SIDEWAYS = (5..8)

    class Refused < StandardError
    end

    Source = Data.define(:id, :path, :crop, :whole) do
      def extension = path.extname.downcase.sub(".jpeg", ".jpg")

      def image? = IMAGES.include?(extension)

      def problems
        [
          ("bad id" unless id.match?(ID)),
          ("no file #{path}" unless path.file?),
          ("#{extension} is not served" if [*IMAGES, *DOCUMENTS].exclude?(extension)),
          ("crop is not [left, top, width, height]" unless crop.nil? || crop_shaped?),
          ("a whole file is not cropped" if whole && crop),
          ("a document is not cropped" if crop && !image?)
        ].compact.map { |text| "#{id}: #{text}" }
      end

      private

      def crop_shaped?
        crop.is_a?(Array) && crop.size == 4 && crop.all?(Integer) && crop.min >= 0 && crop.last(2).min.positive?
      end
    end

    def self.read(manifest)
      JSON.parse(Pathname(manifest).read, allow_duplicate_key: false).map do |row|
        Source.new(
          id: row.fetch("id"),
          path: Rails.root.join(row.fetch("path")),
          crop: row["crop"],
          whole: row["whole"] == true
        )
      end
    end

    def initialize(sources:, directory: SharedAssets.directory(Calligraphy::MOUNT))
      @sources = sources
      @directory = Pathname(directory)
    end

    def call
      refuse_unusable
      @directory.mkpath
      names = @sources.sort_by(&:id).to_h { |source| [source.id, publish(source)] }
      sweep(names)
      names
    end

    private

    def refuse_unusable
      twice = @sources.map(&:id).tally.select { |_id, count| count > 1 }.keys.map { |id| "#{id}: listed twice" }
      wrong = twice + @sources.flat_map(&:problems)
      raise Refused, wrong.join("\n") if wrong.any?
    end

    def publish(source)
      return {"file" => keep(source.path, source), "bytes" => source.path.size} unless source.image?

      width, height = size(source.path)
      refuse_outside(source, width, height)
      as_taken = source.whole || (source.crop.nil? && [width, height].max <= LONG_SIDE)
      return {"file" => keep(source.path, source), "width" => width, "height" => height} if as_taken

      made = prepare(source)
      made.merge("original" => keep(source.path, source), "changes" => changes(source, made))
    end

    def refuse_outside(source, width, height)
      left, top, wide, high = source.crop
      return if left.nil? || (left + wide <= width && top + high <= height)

      raise Refused, "#{source.id}: crop leaves the picture of #{width}x#{height}"
    end

    def prepare(source)
      Dir.mktmpdir do |workspace|
        target = Pathname(workspace).join("web#{REDUCED}")
        vips(
          "vipsthumbnail",
          cut(source, Pathname(workspace)),
          "--size",
          "#{LONG_SIDE}x#{LONG_SIDE}>",
          "--output",
          "#{target}#{SAVE}"
        )
        width, height = size(target)
        {"file" => keep(target, source, REDUCED), "width" => width, "height" => height}
      end
    end

    def changes(source, made)
      full = source.crop ? source.crop.last(2) : size(source.path)
      [("cropped" if source.crop), ("reduced" if made.values_at("width", "height") != full)].compact
    end

    def cut(source, workspace)
      return source.path if source.crop.nil?

      upright = workspace.join("upright.v")
      part = workspace.join("part.v")
      vips("vips", "autorot", source.path, upright)
      vips("vips", "crop", upright, part, *source.crop)
      part
    end

    def keep(path, source, extension = source.extension)
      name = "#{source.id}-#{Digest::SHA256.file(path).hexdigest[0, 8]}#{extension}"
      FileUtils.cp(path, @directory.join(name))
      name
    end

    def size(path)
      header = vips("vipsheader", "-a", path)
      sides = %w[width height].map { |side| Integer(header[/^#{side}: (\d+)/, 1]) }
      SIDEWAYS.cover?(header[/^orientation: (\d+)/, 1].to_i) ? sides.reverse : sides
    end

    def vips(*command)
      output, errors, status = Open3.capture3(*command.map(&:to_s))
      raise Refused, "#{command.first}: #{errors.strip}" unless status.success?

      output
    end

    def sweep(names)
      served = names.values.flat_map { |row| row.values_at("file", "original") }.compact.to_set
      @directory.children.select(&:file?).each do |file|
        name = file.basename.to_s
        file.delete if name.match?(HOSTED) && served.exclude?(name)
      end
    end
  end
end
