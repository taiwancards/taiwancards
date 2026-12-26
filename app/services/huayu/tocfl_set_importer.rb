# frozen_string_literal: true

module Huayu
  class TocflSetImporter
    class Broken < StandardError
    end
    Report = Data.define(:sets, :questions, :clips, :removed)

    INDEXES = {"real" => "tocfl_released.json", "bank" => "tocfl_bank.json"}.freeze
    SPEAKING_INDEX = "tocfl_speaking.json"
    SPEAKING_FOLDER = "bank-speaking"
    OWN = /\A(?:bank|real)-/
    WITHDRAWN = %w[Q00005800 Q01032900].freeze

    def initialize(
      kit:,
      bundles: TocflBundles.source_root,
      media: TocflBundles.audio_root,
      index: AppData.target_path(TocflPapers::SETS_PATH),
      speaking: AppData.target_path(TocflSpeaking::PATH)
    )
      @kit = Pathname(kit)
      @bundles = Pathname(bundles)
      @media = Pathname(media)
      @index = Pathname(index)
      @speaking = Pathname(speaking)
    end

    def call
      sets = INDEXES.flat_map { |kind, file| load_sets(kind, file) }
      tasks = JSON.parse(@kit.join(SPEAKING_INDEX).read)
      clips = clips_of(sets) + tasks["tasks"].flat_map { |task| samples_of(task) }
      problems = sets.flat_map { |row, bundle| problems_in(row, bundle) } + missing(tasks, clips)
      raise Broken, problems.join("\n") if problems.any?

      removed = prune(sets, clips)
      sets.map(&:last).each { |bundle| place(bundle) }
      place_speaking(tasks)
      clips.each { |clip| copy(@kit.join("media", clip), @media.join(clip)) }
      write(@index, {"sets" => sets.map(&:first)})
      write(@speaking, {"audio" => SPEAKING_FOLDER, "tasks" => tasks["tasks"]})
      Report.new(sets: sets.size, questions: sets.sum { |row, _| row["count"] }, clips: clips.size, removed:)
    end

    private

    def load_sets(kind, file)
      JSON.parse(@kit.join(file).read).fetch("sets").filter_map do |row|
        bundle = JSON.parse(@kit.join("bundles", row["slug"], TocflBundles::BUNDLE_FILE).read)
        next [row.merge("kind" => kind), bundle] if bundle["key"] != row["answers"]

        withdraw(bundle)
        next if bundle["count"].zero?

        [index_row(kind, row, bundle), bundle]
      end
    end

    def index_row(kind, row, bundle)
      row
        .slice("slug", "band", "set")
        .merge(
          "kind" => kind,
          "type" => row["type"],
          "title" => row["title"],
          "skill" => row["skill"],
          "audio" => bundle["audio"],
          "answers" => bundle["key"],
          "count" => bundle["count"]
        )
        .compact
    end

    def withdraw(bundle)
      groups = bundle["parts"].flat_map { |part| part["groups"] }
      return if groups.none? { |group| WITHDRAWN.include?(group["id"]) }

      bundle["parts"].each { |part| part["groups"].reject! { |group| WITHDRAWN.include?(group["id"]) } }
      bundle["parts"].reject! { |part| part["groups"].empty? }
      items = bundle["parts"].flat_map { |part| part["groups"] }.flat_map { |group| group["items"] }
      letters = items.map { |item| bundle["key"][item["n"].to_s] }
      items.each.with_index(1) { |item, number| item["n"] = number }
      bundle["key"] = letters.each.with_index(1).to_h { |letter, number| [number.to_s, letter] }
      bundle["count"] = items.size
      bundle["image_sizes"] = bundle["image_sizes"].slice(*images_of(bundle))
    end

    def problems_in(row, bundle)
      slug = row["slug"]
      groups = bundle["parts"].flat_map { |part| part["groups"] }
      items = groups.flat_map { |group| group["items"] }
      found = []
      found << "#{slug}: the bundle's key differs from the index" if bundle["key"] != row["answers"]
      found << "#{slug}: question numbers do not run from 1" if items.pluck("n") != (1..items.size).to_a
      items.each do |item|
        letter = bundle["key"][item["n"].to_s]
        found << "#{slug} ##{item["n"]}: no option #{letter}" if item["options"].pluck("k").exclude?(letter)
      end

      if row["kind"] == "real" && groups.any? { |group| group["transcript"].present? }
        found << "#{slug}: released items carry a transcript"
      end

      images_of(bundle).each do |path|
        found << "#{slug}: #{path} is missing" unless @kit.join("bundles", slug, path).file?
      end

      found
    end

    def missing(tasks, clips)
      pictures = tasks["tasks"].pluck("image").map { |path| @kit.join("bundles", SPEAKING_FOLDER, path) }
      (pictures + clips.map { |clip| @kit.join("media", clip) }).reject(&:file?).map { |file| "#{file} is missing" }
    end

    def images_of(bundle)
      bundle["parts"]
        .flat_map { |part| part["groups"] }
        .flat_map { |group| [group["context"], *group["items"].flat_map { |item| [item["stem"], *item["options"]] }] }
        .compact
        .flat_map { |piece| [piece["image"], *piece["images"]] }
        .compact
        .uniq
    end

    def clips_of(sets)
      sets
        .flat_map { |_row, bundle|
          bundle["parts"]
            .flat_map { |part| part["groups"] }
            .flat_map { |group| Array(group["clips"]).map { |clip| File.join(bundle["audio"], clip) } }
        }
        .uniq
    end

    def samples_of(task) = task["samples"].map { |sample| File.join(SPEAKING_FOLDER, sample["clip"]) }

    def prune(sets, clips)
      slugs = sets.map { |row, _| row["slug"] }
      stale = @bundles.glob("*").select { |folder|
        folder.basename.to_s.match?(OWN) && slugs.exclude?(folder.basename.to_s)
      }
      kept = clips.to_set
      stale += @media.glob("*/*").select { |file|
        path = file.relative_path_from(@media).to_s
        path.match?(OWN) && kept.exclude?(path)
      }
      stale.each { |path| FileUtils.rm_r(path) }
      stale.map(&:to_s)
    end

    def place(bundle)
      folder = @bundles.join(bundle["slug"])
      images = images_of(bundle)
      folder.glob("img/*").each { |file| file.delete if images.exclude?(file.relative_path_from(folder).to_s) }
      images.each { |path| copy(@kit.join("bundles", bundle["slug"], path), folder.join(path)) }
      write(folder.join(TocflBundles::BUNDLE_FILE), bundle)
    end

    def place_speaking(tasks)
      folder = @bundles.join(TocflSpeaking::SLUG)
      images = tasks["tasks"].pluck("image")
      folder.glob("img/*").each { |file| file.delete if images.exclude?(file.relative_path_from(folder).to_s) }
      images.each { |path| copy(@kit.join("bundles", SPEAKING_FOLDER, path), folder.join(path)) }
    end

    def copy(source, target)
      return if target.file? && FileUtils.identical?(source, target)

      target.dirname.mkpath
      FileUtils.cp(source, target)
    end

    def write(target, payload)
      text = "#{JSON.pretty_generate(payload)}\n"
      return if target.file? && target.read == text

      target.dirname.mkpath
      target.write(text)
    end
  end
end
