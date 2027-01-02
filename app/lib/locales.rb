# frozen_string_literal: true

module Locales
  class Fallback < String
  end

  ALL = %w[en ru vi de id ja].freeze
  CHOICE = %w[en vi id ja de ru].freeze
  KEYS = {"id" => "ind"}.freeze
  STORED = ALL.map { |code| KEYS.fetch(code, code) }.freeze
  LEGACY = {"in" => "id"}.freeze
  DEFAULT = "en"
  PATTERN = Regexp.union(ALL)
  OPEN_GRAPH = {"en" => "en_US", "ru" => "ru_RU", "vi" => "vi_VN", "de" => "de_DE", "id" => "id_ID",
                "ja" => "ja_JP"}.freeze
  HAN_PROSE = %w[ja].freeze
  OWN_SENTENCES_ONLY = %w[ja].freeze
  KANJI_READERS = %w[ja].freeze
  OLD_CHINESE_READERS = %w[ru].freeze
  EDITIONS = {"/kanji" => KANJI_READERS, "/old-chinese" => OLD_CHINESE_READERS}.freeze
  HAN_VIET_READERS = %w[vi].freeze
  COUNTRIES = {
    "VN" => "vi",
    **%w[RU UA BY KZ KG UZ TJ TM AM AZ MD].index_with { |_country| "ru" },
    **%w[DE AT CH LI LU].index_with { |_country| "de" },
    "ID" => "id",
    "JP" => "ja"
  }.freeze
  COUNTRY_VETOES = {"CH" => %w[fr it rm], "LU" => %w[fr]}.freeze

  module_function

  def known?(code) = ALL.include?(code.to_s)

  def writes_han?(locale = I18n.locale) = HAN_PROSE.include?(locale.to_s)

  def kanji_bridge?(locale = I18n.locale) = KANJI_READERS.include?(locale.to_s)

  def han_viet?(locale = I18n.locale) = HAN_VIET_READERS.include?(locale.to_s)

  def old_chinese?(locale = I18n.locale) = OLD_CHINESE_READERS.include?(locale.to_s)

  def serves?(path, locale)
    _section, readers = EDITIONS.find { |section, _readers| path == section || path.start_with?("#{section}/") }
    readers.nil? || readers.include?(locale.to_s)
  end

  def key(locale = I18n.locale) = KEYS.fetch(locale.to_s, locale.to_s)

  def pick(source, locale = I18n.locale)
    return nil if source.blank?

    source[key(locale)].presence || fallback(source[DEFAULT], locale)
  end

  def picked(source, locale = I18n.locale)
    source.to_h[key(locale)].present? ? key(locale) : DEFAULT
  end

  def sentence(source, locale = I18n.locale)
    return pick(source, locale) unless OWN_SENTENCES_ONLY.include?(locale.to_s)

    source.to_h[key(locale)].presence
  end

  def fallback(text, locale = I18n.locale)
    return text unless text.is_a?(String) && writes_han?(locale)

    Fallback.new(text)
  end

  def resolve(url:, stored: nil, header: nil, country: nil)
    return url.to_s if known?(url)
    return stored.to_s if known?(stored)

    guess(header:, country:)
  end

  def guess(header: nil, country: nil)
    said = from_header(header)
    return said if said && said != DEFAULT

    from_country(country, header:) || said || DEFAULT
  end

  def from_country(country, header: nil)
    code = country.to_s.upcase
    return nil if spoken(header).intersect?(COUNTRY_VETOES.fetch(code, []))

    COUNTRIES[code]
  end

  def for_signup(page:, stored: nil, header: nil, country: nil)
    return page.to_s if known?(page) && page.to_s != DEFAULT

    resolve(url: nil, stored:, header:, country:)
  end

  def from_header(header) = spoken(header).find { |code| known?(code) }

  def spoken(header)
    header.to_s.split(",").map { |part|
      code = part.split(";").first.to_s.strip.downcase.split("-").first
      LEGACY.fetch(code, code)
    }
  end

  def addressable?(request)
    request.get? && !request.xhr? && html_wanted?(request) && !request.path.start_with?("/rails/")
  end

  def html_wanted?(request)
    request.format.html? || request.formats.any? { |format| format.to_s == "*/*" }
  end

  def alternates(url)
    path = strip(split_origin(url.to_s).last.split("?").first)
    ALL.select { |code| serves?(path, code) }.index_with { |code| swap(url, code) }
  end

  BARE = %r{\A/(?:up|auth|audio|manifest|\.well-known|configurations|assets|rails|locale|time_zone|sitemap|sitemaps|
    textbook/audio|listening/clips|word_clips|export|tones/refill|n|l|u|hit|unsubscribe|reminders/run|
    newsletter_images|letter_opener|
    characters/[^/]+/strokes|scans|course/countries|changelog/(?:news|seen)|
    pronunciation/(?:health|grade|thresholds|templates)|research_(?:tw|cn))(?:/|\.|\z|\?)}x

  def prefixable?(path)
    return false unless path.to_s.start_with?("/")

    !path.match?(BARE) && !path.match?(%r{\A/(?:#{ALL.join("|")})(?:/|\z|\?)})
  end

  def prefix(path)
    path.to_s[%r{\A/(#{ALL.join("|")})(?=/|\z|\?)}, 1]
  end

  def strip(path)
    stripped = path.to_s.sub(%r{\A/(?:#{ALL.join("|")})(?=/|\z)}, "")
    stripped.presence || "/"
  end

  def swap(url, code)
    origin, path = split_origin(url.to_s)
    body, query = path.split("?", 2)
    "#{origin}/#{code}#{strip(body).sub(%r{\A/\z}, "")}#{"?#{query}" if query}"
  end

  def split_origin(url)
    match = url.match(%r{\A(\w+://[^/]+)(/.*)?\z})
    return [match[1], match[2].presence || "/"] if match

    ["", url.presence || "/"]
  end
end
