# frozen_string_literal: true

module Site
  class Sitemap
    CHUNK = 5_000
    SECTION_SUFFIX = ".xml.gz"

    SECTIONS = %w[pages characters dict grammar lists].freeze

    HUBS = %w[
      /dict
      /characters
      /chengyu
      /liangci
      /liangci/game
      /zhuci
      /radicals
      /tocfl
      /tocfl/exam
      /tbcl
      /grammar
      /pairs
      /hanzi
      /copybook
      /cangjie
      /cangjie/lessons
      /tones
      /syllables
      /practice/zhuyin
      /practice/numbers
      /practice/dictation
      /practice/listening
      /practice/characters
      /handwriting
      /everyday
      /phrases
      /notices
      /laws
      /naturalization
      /naturalization/written
      /naturalization/oral
      /medicine
      /culture
      /games
      /calendar
      /calendar/festivals
      /map
      /metro
      /variants
      /kanji
      /course
      /graded
      /graded/taiwan
      /graded/zhuyin
      /menu
    ]
      .freeze
    HEAVY_SECTIONS = %w[characters dict].freeze

    def self.warm! = HEAVY_SECTIONS.each { |section| paths(section) }

    def self.paths(section)
      Rails.cache.fetch(["sitemaps", "paths", section], expires_in: ContentCache::TTL) { listed(section) }
    end

    def self.listed(section)
      case section
      when "characters"
        entry_paths(Lexeme.where(kind: :character), "/characters")
      when "dict"
        entry_paths(Lexeme.where(kind: %i[word collocation]), "/dict")
      end
    end

    def self.entry_paths(scope, prefix)
      scope.where(WORTH_INDEXING).order(:text).pluck(:text).map { |text| "#{prefix}/#{ERB::Util.url_encode(text)}" }
    end

    WORTH_INDEXING = "lexemes.readings ->> 'zhuyin' IS NOT NULL OR " \
      "EXISTS (SELECT 1 FROM lexeme_senses s WHERE s.lexeme_id = lexemes.id)"

    private_class_method :listed, :entry_paths

    def initialize(origin:)
      @origin = origin.to_s.chomp("/")
    end

    def index
      names.map { |name| {loc: "#{@origin}/sitemaps/#{name}#{SECTION_SUFFIX}"} }
    end

    def names
      @names ||= SECTIONS.flat_map do |section|
        pages = [(count_for(section).to_f / CHUNK).ceil, 1].max
        pages == 1 ? [section] : (1..pages).map { |page| "#{section}-#{page}" }
      end
    end

    def index_xml
      body = index.map { |row| "  <sitemap><loc>#{CGI.escapeHTML(row[:loc])}</loc></sitemap>" }
      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <sitemapindex xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
        #{body.join("\n")}
        </sitemapindex>
      XML
    end

    def urlset_xml(name)
      rows = entries(name)
      return nil if rows.empty?

      body = rows.map do |row|
        links = row[:alternates].map do |code, href|
          "    <xhtml:link rel=\"alternate\" hreflang=\"#{code}\" href=\"#{CGI.escapeHTML(href)}\"/>"
        end

        links << "    <xhtml:link rel=\"alternate\" hreflang=\"x-default\" href=\"#{CGI.escapeHTML(row[:default])}\"/>"
        "  <url>\n    <loc>#{CGI.escapeHTML(row[:loc])}</loc>\n#{links.join("\n")}\n  </url>"
      end

      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
        #{body.join("\n")}
        </urlset>
      XML
    end

    def entries(name)
      section, page = split(name)
      return [] unless SECTIONS.include?(section)

      slice = paths_for(section)
      slice = slice[((page - 1) * CHUNK), CHUNK].to_a if page
      slice.map { |path| localized(path) }
    end

    def paths_for(section) = build(section)

    def count_for(section)
      case section
      when "pages"
        HUBS.length + optional_pages.length
      when *HEAVY_SECTIONS
        paths_for(section).length
      when "grammar"
        Huayu::GrammarLessons.taught.length
      when "lists"
        list_paths.length
      else
        0
      end
    end

    private

    def split(name)
      match = name.to_s.match(/\A(.+?)(?:-(\d+))?\z/)
      [match[1], match[2]&.to_i]
    end

    def localized(path)
      served = locales_for(path)
      home = served.include?(Locales::DEFAULT) ? Locales::DEFAULT : served.first
      {
        loc: url(path, home),
        alternates: served.map { |code| [code, url(path, code)] },
        default: url(path, home)
      }
    end

    def locales_for(path) = Locales::ALL.select { |code| Locales.serves?(path, code) }

    def url(path, code) = "#{@origin}/#{code}#{path unless path == "/"}"

    def build(section)
      case section
      when "pages"
        HUBS + optional_pages
      when *HEAVY_SECTIONS
        self.class.paths(section)
      when "grammar"
        grammar_paths
      when "lists"
        list_paths
      else
        []
      end
    end

    def optional_pages
      (Huayu::TaiwanNames.available? ? ["/names"] : []) +
        changelog_paths +
        cangjie_paths +
        pair_paths +
        calligraphy_paths +
        wenyan_paths +
        old_chinese_paths +
        course_paths +
        notice_paths +
        law_paths
    end

    def calligraphy_paths
      Huayu::Calligraphy.listed.map { |page| page == "start" ? "/calligraphy" : "/calligraphy/#{page}" } +
        Huayu::Calligraphy.listed_scripts.map { |script| "/calligraphy/scripts/#{script}" }
    end

    def wenyan_paths = ["/wenyan", *Huayu::WenyanLessons.lessons.map { |lesson| "/wenyan/#{lesson.slug}" }]

    def old_chinese_paths
      ["/old-chinese", *Huayu::OldChineseLessons.lessons.map { |lesson| "/old-chinese/#{lesson.slug}" }]
    end

    def changelog_paths = Changelog.new.any? ? ["/changelog"] : []

    def notice_paths = Huayu::TaiwanNotices.situations.map { |situation| "/notices/#{situation}" }

    def law_paths = Huayu::EverydayLaw.topics.map { |topic| "/laws/#{topic}" }

    def course_paths = Huayu::CourseLessons.lessons.map { |lesson| "/course/#{lesson.slug}" }

    def pair_paths = Huayu::WordPairs.lessons.map { |pair| "/pairs/#{pair.slug}" }

    def cangjie_paths
      Huayu::CangjieLessons.all.map { |lesson| "/cangjie/lessons/#{lesson.slug}" }
    end

    def grammar_paths
      Huayu::GrammarLessons.taught.map { |lesson| "/grammar/#{lesson.id}" }
    end

    def list_paths
      radicals = Lexeme
        .where(kind: :radical)
        .order(:text)
        .pluck(:text)
        .map { |text| "/radicals/#{ERB::Util.url_encode(text)}" }
      measures = Lexeme
        .where(kind: :measure_word)
        .order(:text)
        .pluck(:text)
        .map { |text| "/liangci/#{ERB::Util.url_encode(text)}" }
      particles = Lexeme
        .where(kind: :particle)
        .order(:text)
        .pluck(:text)
        .map { |text| "/zhuci/#{ERB::Util.url_encode(text)}" }
      tocfl = Collection.curated.tocfl.order(:id).pluck(:id).map { |id| "/tocfl/#{id}" }
      tbcl = Huayu::TbclReadiness::GRADES.map { |grade| "/tbcl/#{grade}" }

      radicals + measures + particles + tocfl + tbcl
    end
  end
end
