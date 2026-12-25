# frozen_string_literal: true

module Huayu
  class Calligraphy
    LISTS = %w[works videos downloads].freeze
    FILES = %w[
      sources
      labels
      path
      tools
      check
      materials
      hand
      strokes
      structure
      scripts
      taiwan
      terms
      works
      videos
      downloads
    ]
      .freeze
    DATA = FILES
      .to_h { |name|
        [
          name,
          JsonData.new(
            "huayu/calligraphy_#{name}.json",
            default: LISTS.include?(name) ? [] : {},
            watch: Rails.env.development?
          )
        ]
      }
      .freeze
    SEAL = JsonData.new("huayu/seal_attested.json")
    PAGES = %w[start tools brush hand strokes structure scripts works videos check words taiwan].freeze
    SCRIPTS = %w[regular clerical seal running cursive].freeze
    FONTS = {"clerical" => "moe_li", "seal" => "chongxi_seal"}.freeze
    TOPICS = %w[tools grip stroke structure care script piece].freeze
    MOUNT = "calligraphy"
    EMBED_HOST = "https://www.youtube-nocookie.com"

    Term = Data.define(:han, :name, :gloss)
    Position = Data.define(:who, :says)
    Step = Data.define(:key, :title, :body, :links)
    Tool = Data.define(:key, :name, :behavior, :shows, :cell, :sheet) do
      def brush? = Rack::Utils.parse_query(sheet)["tool"] == "brush"
    end

    SizeRule = Data.define(:factor)
    Stroke = Data.define(:text, :guide, :blocks)
    VideoOnly = Data.define(:text, :videos)
    Model = Data.define(:work, :name, :note)
    Script = Data.define(:id, :han, :blocks, :models, :videos)
    Place = Data.define(:key, :name, :city, :url, :body)
    TermGroup = Data.define(:key, :title, :terms, :japanese_notes)
    Group = Data.define(:key, :title, :items)
    Rule = Data.define(:key, :term, :title, :body, :examples, :videos)

    Block = Data.define(
      :key,
      :kind,
      :title,
      :body,
      :steps,
      :positions,
      :model,
      :videos,
      :sheet,
      :terms
    )

    Work = Data.define(
      :id,
      :title,
      :writer,
      :date,
      :script,
      :kind,
      :holder,
      :institution,
      :source_url,
      :accessed,
      :rights_words,
      :decision,
      :file,
      :original,
      :width,
      :height,
      :characters,
      :note
    ) do
      def taken? = decision == "taken" && file.present?

      def image_url = SharedAssets.url_for(MOUNT, file)

      def original_url = SharedAssets.url_for(MOUNT, original.presence || file)
    end

    Video = Data.define(
      :id,
      :title,
      :master,
      :institution,
      :platform,
      :video_id,
      :url,
      :embed,
      :seconds,
      :topic,
      :script,
      :strokes,
      :path_step,
      :accessed,
      :language,
      :channel,
      :tool,
      :rank,
      :rule,
      :description
    ) do
      def best? = rank != "more"

      def embeddable? = embed == true && platform == "youtube" && video_id.present?

      def embed_url = "#{EMBED_HOST}/embed/#{video_id}"

      def length = seconds.to_i.positive? ? format("%d:%02d", *seconds.divmod(60)) : nil
    end

    Download = Data.define(
      :id,
      :title,
      :author,
      :institution,
      :url,
      :accessed,
      :rights_words,
      :license,
      :license_url,
      :page,
      :decision,
      :pages,
      :bytes,
      :files,
      :inside
    ) do
      def taken? = decision == "taken" && files.any?

      def megabytes = bytes && (bytes / 1.megabyte.to_f).ceil(1)

      def file_urls = files.map { |file| SharedAssets.url_for(MOUNT, file) }
    end

    DownloadFile = Data.define(:id, :number, :url)

    class << self
      def ready?(page) = contents(page).any?

      def listed = ready?("start") ? PAGES.select { |page| ready?(page) } : []

      def listed_scripts = listed.include?("scripts") ? SCRIPTS.select { |id| ready?(id) } : []

      def label(key) = Locales.pick(DATA["labels"].value.dig("labels", key))

      def glossary
        rows("labels", "terms").to_h do |row|
          [row["han"], Term.new(han: row["han"], name: pick(row, "name"), gloss: pick(row, "gloss"))]
        end
      end

      def path = rows("path", "steps").map { |row|
        Step.new(key: row["key"], title: pick(row, "title"), body: pick(row, "body"), links: Array(row["links"]))
      }

      def tools
        rows("tools", "tools").map do |row|
          Tool.new(
            key: row["key"],
            name: pick(row, "name"),
            behavior: row["behavior"],
            shows: pick(row, "shows"),
            cell: row["cell"],
            sheet: row["sheet"]
          )
        end
      end

      def size_rule
        row = DATA["materials"].value["size_rule"]
        return if row.nil?

        SizeRule.new(factor: row["factor"])
      end

      def blocks(file, list = "blocks") = build_blocks(DATA.fetch(file).value[list])

      def strokes
        rows("strokes", "strokes").map do |row|
          Stroke.new(text: row["stroke"], guide: row["guide"], blocks: build_blocks(row["blocks"]))
        end
      end

      def strokes_in_videos
        rows("strokes", "video_only")
          .map { |row| VideoOnly.new(text: row["stroke"], videos: videos_named(row["videos"])) }
          .select { |row| row.videos.any? }
      end

      def brush_stroke(guide)
        return unless listed.include?("strokes")

        rows("strokes", "strokes").find { |row| row["guide"] == guide }&.fetch("stroke")
      end

      def rules
        shown = videos.group_by(&:rule)
        rows("structure", "rules").map do |row|
          Rule.new(
            key: row["key"],
            term: row["term"],
            title: pick(row, "title"),
            body: pick(row, "body"),
            examples: Array(row["examples"]),
            videos: shown.fetch(row["key"], [])
          )
        end
      end

      def script(id)
        row = script_row(id)
        Script.new(
          id:,
          han: row["han"],
          blocks: build_blocks(row["blocks"]),
          models: Array(row["models"]).filter_map { |model| build_model(model) },
          videos: script_videos(id)
        )
      end

      def groups
        rows("check", "groups").map do |row|
          Group.new(
            key: row["key"],
            title: pick(row, "title"),
            items: Array(row["items"]).filter_map { |item| Locales.pick(item) }
          )
        end
      end

      def term_groups
        rows("terms", "groups").map do |row|
          TermGroup.new(
            key: row["key"],
            title: pick(row, "title"),
            terms: Array(row["terms"]),
            japanese_notes: row["ja_notes"].to_h.transform_values { |entry| entry["note"] }
          )
        end
      end

      def places
        rows("taiwan", "places").map do |row|
          Place.new(key: row["key"], name: row["name"], city: row["city"], url: row["url"], body: pick(row, "body"))
        end
      end

      def works(script: nil) = of_script("works", script).map { |row| build_work(row) }

      def videos(script: nil) = of_script("videos", script).map { |row| build_video(row) }

      def videos_named(ids)
        found = by_id("videos")
        Array(ids).filter_map { |id| found[id] && build_video(found[id]) }
      end

      def script_videos(id)
        shown = of_script("videos", id).select { |row| row["topic"] == "script" }.map { |row| build_video(row) }
        (videos_named(script_row(id)["videos"]) + shown).uniq
      end

      def downloads(page)
        DATA["downloads"].value.select { |row| row["page"] == page }.map { |row| build_download(row) }
      end

      def files
        DATA["downloads"].value.map { |row| build_download(row) }.select(&:taken?).flat_map { |download|
          download.file_urls.each.with_index(1).map { |url, number| DownloadFile.new(id: download.id, number:, url:) }
        }
      end

      def font(script)
        typeface = Fonts::Registry.find(FONTS[script])
        typeface if typeface&.whole? && Fonts::Registry.builds.key?(typeface.id)
      end

      def seal_label(characters)
        composed = SEAL.value["composed"]
        return "seal_general" if composed.nil?

        case characters.uniq.partition { |char| composed.include?(char) }
        in [[], _]
          "seal_attested"
        in [_, []]
          "seal_composed"
        else
          "seal_general"
        end
      end

      def reset! = [*DATA.values, SEAL].each(&:reset!)

      private

      def contents(page)
        case page
        when "start"
          rows("path", "steps")
        when "tools"
          rows("tools", "tools")
        when "brush"
          rows("materials", "blocks")
        when "hand"
          rows("hand", "pen") + rows("hand", "brush")
        when "strokes"
          rows("strokes", "strokes")
        when "structure"
          rows("structure", "rules")
        when "scripts"
          rows("scripts", "overview")
        when "works", "videos"
          DATA[page].value
        when "check"
          rows("check", "groups")
        when "words"
          rows("terms", "groups")
        when "taiwan"
          rows("taiwan", "blocks")
        else
          Array(script_row(page)["blocks"])
        end
      end

      def rows(file, list) = Array(DATA.fetch(file).value[list])

      def script_row(id) = rows("scripts", "scripts").find { |row| row["id"] == id }.to_h

      def pick(row, field) = Locales.pick(row[field])

      def record(type, row, except: [])
        (type.members - except).to_h { |member| [member, row[member.to_s]] }
      end

      def build_blocks(list) = Array(list).map { |row| build_block(row) }

      def build_block(row)
        Block.new(
          key: row["key"],
          kind: row["kind"],
          title: pick(row, "title"),
          body: pick(row, "body"),
          steps: Array(row["steps"]).filter_map { |step| Locales.pick(step) },
          positions: Array(row["positions"]).map { |position|
            Position.new(who: pick(position, "who"), says: pick(position, "says"))
          },
          model: row["model"],
          videos: videos_named(row["videos"]),
          sheet: row["sheet"],
          terms: Array(row["terms"])
        )
      end

      def build_model(row)
        work = by_id("works")[row["work"]]
        return if work.nil? && row["name"].blank?

        Model.new(work: work && build_work(work), name: row["name"], note: pick(row, "note"))
      end

      def build_work(row)
        fields = record(Work, row, except: %i[characters note])
        Work.new(**fields, characters: Array(row["characters"]), note: pick(row, "note"))
      end

      def build_video(row)
        fields = record(Video, row, except: %i[strokes description])
        Video.new(**fields, strokes: Array(row["strokes"]), description: pick(row, "description"))
      end

      def build_download(row)
        fields = record(Download, row, except: %i[files inside])
        files = Array(row["files"]).filter_map { |file| file["file"] }
        Download.new(**fields, files:, inside: pick(row, "inside"))
      end

      def by_id(list) = DATA.fetch(list).value.index_by { |row| row["id"] }

      def of_script(list, script)
        DATA.fetch(list).value.select { |row| script.nil? || row["script"] == script }
      end
    end
  end
end
