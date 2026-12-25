# frozen_string_literal: true

module Fonts
  class Builder
    HAN_SIZE = 30
    HAN_HEIGHT = 40
    ZHUYIN_SIZE = 13
    ZHUYIN_HEIGHT = 22

    def initialize(typeface, workspace:, directory: FontAssets.directory)
      @typeface = typeface
      @workspace = workspace
      @directory = directory
      @toolbox = Toolbox.new(workspace)
      @slicer = Slicer.new(
        @toolbox,
        hinting: typeface.hinting,
        zhuyin: typeface.zhuyin,
        slice_size: typeface.slice_size,
        leading: typeface.page_order ? Registry.page_characters : []
      )
    end

    def call
      prepare
      files = @typeface.sliced? ? slices : [whole]
      install(files.map { |file| file.fetch(:path) })
      stylesheet.write(css(files))
      write_sample
      report(files)
    end

    def sample
      prepare
      write_sample
    end

    private

    def prepare
      @toolbox.prepare
      @sources = SourceFiles.new(@typeface, @workspace).call
      return unless @typeface.renamed
      raise "#{@typeface.id} must stay unchanged, so it cannot be renamed" if @typeface.whole?

      @sources = @sources.to_h do |weight, source|
        target = @workspace.join("renamed-#{weight}#{source.extname}")
        @toolbox.rename(source, target, @typeface.family)
        [weight, target]
      end
    end

    def slices
      plan = @slicer.plan
      @sources.flat_map do |weight, source|
        prefix = @sources.one? ? @typeface.prefix : "#{@typeface.prefix}-#{weight}"
        @slicer.slice(source:, plan:, prefix:, directory: @workspace).map do |path, points|
          {path:, points:, weight:}
        end
      end
    end

    def whole
      raise "#{@typeface.id} needs exactly one file to be served whole" unless @sources.one?

      weight, source = @sources.first
      name = "#{@typeface.prefix}-#{Digest::SHA256.file(source).hexdigest[0, 8]}#{source.extname.downcase}"
      path = @workspace.join(name)
      FileUtils.cp(source, path)
      Registry.record_build(@typeface.id, {"file" => name, "bytes" => path.size})
      {path:, points: nil, weight:}
    end

    def install(paths)
      FileUtils.mkdir_p(@directory)
      stale = @directory.children.select { |file| @typeface.built_file?(file.basename.to_s) }
      FileUtils.rm_f(stale)
      FileUtils.cp(paths, @directory)
    end

    def stylesheet
      directory = @typeface.default? ? "app" : "vendor"
      Rails.root.join(directory, "assets/stylesheets/#{@typeface.stylesheet}.css")
    end

    def css(files)
      faces = files.map do |file|
        source = "#{FontAssets::MOUNT}/#{file.fetch(:path).basename}"
        @slicer.face(family: @typeface.family, weight: file.fetch(:weight), source:, points: file.fetch(:points))
      end

      faces << choice unless @typeface.default?
      faces.join("\n")
    end

    def choice
      <<~CSS
        :root[data-han-font="#{@typeface.id}"] {
          --font-han: "#{@typeface.family}", "#{Registry.default.family}";
        }
      CSS
    end

    def write_sample
      Sample::DIRECTORY.mkpath
      target = Sample::DIRECTORY.join(@typeface.sample_asset)
      source = @sources.values.first
      if @typeface.sliced?
        @toolbox.subset(source, Sample.characters(@typeface).map(&:ord), target, hinting: @typeface.hinting)
      else
        @toolbox.outline(source, outline_fallback, target, sample_rows)
      end
    end

    def outline_fallback = SourceFiles.new(Registry.default, @workspace).call.values.first

    def sample_rows
      Sample::LINES.each_with_index.flat_map do |(han, zhuyin), index|
        [
          {text: han, size: HAN_SIZE, height: index.zero? ? HAN_SIZE : HAN_HEIGHT},
          {text: zhuyin, size: ZHUYIN_SIZE, height: ZHUYIN_HEIGHT}
        ]
      end
    end

    def report(files)
      covered = files.flat_map { |file| file.fetch(:points) || @toolbox.coverage(file.fetch(:path)) }.to_set
      standard = JSON.parse(AppData.path("huayu/moe4808.json").read)
      size = files.sum { |file| file.fetch(:path).size } / 1.megabyte.to_f
      puts(
        "fonts: #{@typeface.id} has #{files.size} files, #{size.round(2)} MB, " \
          "#{standard.count { |character| covered.include?(character.ord) }} of #{standard.size} common characters"
      )
      puts("fonts: faces written to #{stylesheet.relative_path_from(Rails.root)}")
    end
  end
end
