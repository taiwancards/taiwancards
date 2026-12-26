# frozen_string_literal: true

module Huayu
  class CalligraphyCheck
    LANGS = Locales::STORED
    CERTAINTIES = %w[official two_sources maker teacher contrast ours].freeze
    KINDS = {"text" => "body", "steps" => "steps", "contrast" => "positions", "list" => "steps"}.freeze
    MODELS = %w[school ou yan].freeze
    BEHAVIORS = %w[fixed pressure angle direction].freeze
    TOOLS = %w[pen brush].freeze
    RANKS = %w[best more].freeze
    DECISIONS = %w[taken link].freeze
    YOUTUBE_ID = /\A[\w-]{11}\z/
    QUOTED = %w[rights_words].freeze
    WRONG_TAI = /台灣/
    WRONG_CITY = /台(?:北|中|南)/
    WORDING = /
      mainland|материк|КНР|\bPRC\b|путунхуа|putonghua|
      Chinese\ language|китайск\p{L}+\ язык|tiếng\ (?:Trung|Hoa)|Chinesisch|chinesische\p{L}*\ Sprache|
      bahasa\ (?:Cina|China|Tionghoa|Tiongkok)|中国語
    /xi
    PRICE = /NT\$|\$\s?\d|\d\s?\$|[\d０-９]\s*元/

    def self.duplicate_keys(path)
      JSON.parse(path.read, allow_duplicate_key: false)
      nil
    rescue JSON::ParserError => e
      "#{path.basename}: #{e.message}"
    end

    def self.warn_once
      @warned ||= new.call.each { |problem| Rails.logger.warn("calligraphy: #{problem}") }
    end

    def initialize(files = Calligraphy::DATA.transform_values(&:value), seal: Calligraphy::SEAL.value)
      @files = files
      @seal = seal
      @problems = []
    end

    def call
      @files.each { |name, data| walk(name, data) }
      blocks.each { |name, block| check_block(name, block) }
      check_sources
      check_strokes
      check_rules
      check_tools
      check_size_rule
      check_scripts
      check_path
      check_works
      check_videos
      check_term_notes
      check_downloads
      check_seal
      @problems
    end

    private

    def problem(spot, text) = @problems << "#{spot}: #{text}"

    def rows(file, list) = Array(@files[file].to_h[list])

    def ids(list) = (@ids ||= {})[list] ||= Array(@files[list]).to_set { |row| row["id"] }

    def terms = @terms ||= rows("terms", "groups").flat_map { |group| Array(group["terms"]) }.to_set.merge(glossary)

    def glossary = rows("labels", "terms").pluck("han")

    def blocks
      top = %w[path tools check materials taiwan].flat_map { |file| named(file, rows(file, "blocks")) }
      hand = named("hand", rows("hand", "pen") + rows("hand", "brush"))
      strokes = rows("strokes", "head") + rows("strokes", "strokes").flat_map { |row| Array(row["blocks"]) }
      scripts = rows("scripts", "overview") + rows("scripts", "scripts").flat_map { |row| Array(row["blocks"]) }
      top + hand + named("strokes", strokes) + named("scripts", scripts)
    end

    def named(file, list) = list.map { |block| [file, block] }

    def walk(spot, node)
      case node
      when Hash
        return check_text(spot, node) if node.keys.intersect?(LANGS)

        node.except(*QUOTED).each { |key, value| walk("#{spot}.#{key}", value) }
      when Array
        node.each_with_index { |value, at|
          walk("#{spot}[#{(value.is_a?(Hash) && (value["key"] || value["id"])) || at}]", value)
        }
      when String
        check_wording(spot, node)
      end
    end

    def check_text(spot, text)
      problem(spot, "languages are #{text.keys.join(" ")}") unless text.keys.sort == LANGS.sort
      text.each do |lang, value|
        next problem("#{spot}.#{lang}", "blank") if value.blank?

        problem("#{spot}.#{lang}", "space at the edge") if value != value.strip
        check_wording("#{spot}.#{lang}", value, lang)
      end
    end

    def check_wording(spot, value, lang = nil)
      problem(spot, "臺 is written 台") if value.match?(WRONG_TAI) || (lang != "ja" && value.match?(WRONG_CITY))
      return if lang.nil?

      problem(spot, "says #{value[WORDING]}") if value.match?(WORDING)
      problem(spot, "names a price: #{value[PRICE]}") if value.match?(PRICE)
    end

    def check_block(file, block)
      spot = "#{file} #{block["key"]}"
      field = KINDS[block["kind"]]
      problem(spot, "unknown kind #{block["kind"].inspect}") if field.nil?
      problem(spot, "no #{field}") if field && block[field].blank?
      problem(spot, "fewer than two positions") if block["kind"] == "contrast" && Array(block["positions"]).size < 2
      problem(spot, "unknown model #{block["model"].inspect}") if block.key?("model") && MODELS.exclude?(block["model"])
      block.each { |key, value| problem(spot, "#{key} is empty") if value.blank? }
      check_certainty(spot, block)
      check_references(spot, "videos", block["videos"], ids("videos"))
      check_references(spot, "terms", block["terms"], terms)
      check_sheet(spot, block["sheet"])
    end

    def check_certainty(spot, row)
      certainty = row["certainty"]
      sources = Array(row["sources"])
      return problem(spot, "unknown certainty #{certainty.inspect}") if CERTAINTIES.exclude?(certainty)

      check_references(spot, "sources", sources, @files["sources"])
      check_references(spot, "sources_ja", row["sources_ja"], @files["sources"])
      problem(spot, "no sources") if certainty != "ours" && sources.empty?
      problem(spot, "two_sources with #{sources.uniq.size}") if certainty == "two_sources" && sources.uniq.size < 2
    end

    def check_references(spot, field, used, known)
      Array(used).each { |id| problem(spot, "#{field}: no #{id}") unless known.include?(id) }
    end

    def check_sheet(spot, sheet)
      return if sheet.nil?

      check_drawn(spot, Rack::Utils.parse_query(sheet)["text"].to_s.scan(/\p{Han}/))
    end

    def check_drawn(spot, characters)
      characters.each { |char| problem(spot, "#{char} has no stroke data") unless StrokeData.has?(char) }
    end

    def check_sources
      @files["sources"].each { |id, source| check_present("sources #{id}", source, %w[title url read]) }
    end

    def check_strokes
      guides = StrokeGuide::DATA.value["strokes"].to_a.to_set { |row| row["text"] }
      rows("strokes", "strokes").each do |row|
        check_references("strokes #{row["stroke"]}", "guide", row["guide"], guides)
      end

      rows("strokes", "video_only").each do |row|
        check_references("strokes #{row["stroke"]}", "videos", row["videos"], ids("videos"))
      end

      blocks.each do |file, block|
        next unless file == "strokes" && block["certainty"] == "two_sources"

        origins = Array(block["sources"]).filter_map { |id| @files["sources"].dig(id, "origin") }.uniq
        problem("strokes #{block["key"]}", "sources of one origin: #{origins.join(" ")}") if origins.size < 2
      end
    end

    def check_rules
      rows("structure", "rules").each do |rule|
        spot = "structure #{rule["key"]}"
        check_certainty(spot, rule)
        check_drawn(spot, Array(rule["examples"]))
      end
    end

    def check_tools
      rows("tools", "tools").each do |tool|
        spot = "tools #{tool["key"]}"
        problem(spot, "unknown behavior #{tool["behavior"].inspect}") if BEHAVIORS.exclude?(tool["behavior"])
        check_sheet(spot, tool["sheet"])
      end

      rows("check", "groups").each do |group|
        problem("check #{group["key"]}", "unknown certainty") if CERTAINTIES.exclude?(group["certainty"])
      end
    end

    def check_size_rule
      rule = @files["materials"].to_h["size_rule"]
      return if rule.nil?

      problem("materials size_rule", "factor is #{rule["factor"].inspect}") unless rule["factor"].to_f.positive?
      %w[sources sources_ja].each do |field|
        check_references("materials size_rule", field, rule[field], @files["sources"])
      end
    end

    def check_scripts
      rows("scripts", "scripts").each do |script|
        spot = "scripts #{script["id"]}"
        problem(spot, "unknown script") if Calligraphy::SCRIPTS.exclude?(script["id"])
        check_font(spot, script)
        check_references(spot, "videos", script["videos"], ids("videos"))
        check_references(spot, "work", Array(script["models"]).pluck("work").compact, ids("works"))
      end
    end

    def check_font(spot, script)
      font = script["font"]
      problem(spot, "font is #{font.inspect}") if font != Calligraphy::FONTS[script["id"]]
      problem(spot, "no font #{font}") if font && Fonts::Registry.ids.exclude?(font)
    end

    def check_path
      pages = [*Calligraphy::PAGES, *Calligraphy::SCRIPTS, "copybook"]
      rows("path", "steps").each do |step|
        Array(step["links"]).each do |link|
          check_references("path #{step["key"]}", "page", link["page"], pages)
          check_sheet("path #{step["key"]}", link["sheet"])
        end
      end
    end

    def check_works
      Array(@files["works"]).each do |work|
        spot = "works #{work["id"]}"
        required = %w[title rights_words source_url accessed]
        required << "file" if work["decision"] == "taken"
        check_present(spot, work, required)
        problem(spot, "no holder or institution") if work["holder"].blank? && work["institution"].blank?
        problem(spot, "unknown decision") if DECISIONS.exclude?(work["decision"])
        problem(spot, "unknown script") if Calligraphy::SCRIPTS.exclude?(work["script"])
      end
    end

    def check_videos
      rules = rows("structure", "rules").pluck("key")
      Array(@files["videos"]).each do |video|
        spot = "videos #{video["id"]}"
        check_present(spot, video, %w[title url rights_words accessed])
        problem(spot, "unknown rank") if video["rank"] && RANKS.exclude?(video["rank"])
        problem(spot, "unknown tool") if video["tool"] && TOOLS.exclude?(video["tool"])
        check_references(spot, "rule", video["rule"], rules)
        problem(spot, "unknown topic") if Calligraphy::TOPICS.exclude?(video["topic"])
        problem(spot, "unknown script") if video["script"] && Calligraphy::SCRIPTS.exclude?(video["script"])
        next unless video["platform"] == "youtube"

        problem(spot, "no video id") unless video["video_id"].to_s.match?(YOUTUBE_ID)
      end
    end

    def check_term_notes
      rows("terms", "groups").each do |group|
        group["ja_notes"].to_h.each do |term, entry|
          spot = "terms #{group["key"]} #{term}"
          problem(spot, "note on a word that is not listed") if Array(group["terms"]).exclude?(term)
          check_present(spot, entry, %w[note])
        end
      end
    end

    def check_downloads
      Array(@files["downloads"]).each do |download|
        spot = "downloads #{download["id"]}"
        check_present(spot, download, %w[title url rights_words accessed])
        check_references(spot, "page", download["page"], [*Calligraphy::PAGES, *Calligraphy::SCRIPTS])
        problem(spot, "unknown decision") if DECISIONS.exclude?(download["decision"])
        next unless download["decision"] == "taken"

        files = Array(download["files"])
        problem(spot, "no file") if files.empty? || files.any? { |file| file["file"].blank? }
      end
    end

    def check_present(spot, row, fields)
      fields.each { |field| problem(spot, "no #{field}") if row[field].blank? }
    end

    def check_seal
      return if @seal["composed"].blank?

      standard = JSON.parse(AppData.path("huayu/moe4808.json").read)
      extra = @seal["composed"] - standard
      problem("seal_attested", "outside the standard list: #{extra.join}") if extra.any?
    end
  end
end
