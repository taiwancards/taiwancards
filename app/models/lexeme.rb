# frozen_string_literal: true

class Lexeme < ApplicationRecord
  before_destroy :remember_placements
  after_destroy :tidy_decks

  has_many :memories, class_name: "LexemeMemory", dependent: :destroy
  has_many :pronunciation_attempts, dependent: :delete_all
  has_many :pronunciation_recordings, dependent: :delete_all
  has_many :parent_links, class_name: "LexemeLink", foreign_key: :child_id, dependent: :destroy, inverse_of: :child
  has_many(
    :child_links,
    -> { order(:position) },
    class_name: "LexemeLink",
    foreign_key: :parent_id,
    dependent: :destroy,
    inverse_of: :parent
  )
  has_many :components, through: :child_links, source: :child
  has_many :containers, -> { where.not(kind: kinds.fetch("phrase")) }, through: :parent_links, source: :parent
  has_many :collection_items, dependent: :delete_all
  has_many :collections, through: :collection_items

  has_many :lexeme_content_sources, dependent: :delete_all
  has_many :content_sources, through: :lexeme_content_sources
  has_many :senses, -> { order(:position) }, class_name: "LexemeSense", dependent: :destroy, inverse_of: :lexeme
  has_many :sense_examples, dependent: :nullify
  has_one :sentence_profile, dependent: :destroy

  enum(
    :kind,
    {
      character: 0,
      word: 1,
      phrase: 2,
      radical: 3,
      sentence: 4,
      collocation: 5,
      measure_word: 6,
      grammar: 7,
      particle: 8,
      pointer: 9
    }
  )

  DICTIONARY_KINDS = %i[word collocation].freeze
  DICTIONARY_SOURCES = %w[TBCL TOCFL Textbook].freeze
  PAGE_SOURCES = ["Taiwan everyday", "Taiwan medicine", "Taiwan games", "Taiwan places"].freeze
  PAGE_KEY = "page"
  PAGE_DESCRIPTIONS = %w[
    taiwan_only
    register
    insult
    origin
    note
    tier
    facets
    china
    hokkien
    examples
    abbr
    full
    capital
  ]
    .freeze
  INTIMATE_TOPIC = "intimacy"
  LABELED_TOPICS = [INTIMATE_TOPIC, "lgbt"].freeze
  VULGAR = "vulgar"
  PUBLIC_ID_KINDS = %i[sentence].freeze
  PUBLIC_ID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i

  validates :text, presence: true, uniqueness: {scope: :kind}
  validate :attributed_material_has_a_source

  before_create :assign_public_id

  def to_param
    public_id.presence || id&.to_s
  end

  scope :ordered, -> { order(:kind, :text) }
  scope(
    :practice_phrases,
    -> {
      where(kind: :phrase)
        .where("jsonb_exists(lexemes.data, 'drill') OR lexemes.data ->> 'sentence' = 'true'")
    }
  )
  scope :with_source, -> (tag) { where("sources @> ?", [tag].to_json) }

  RADICAL_NUMBER_SQL = "(lexemes.data ->> 'radical_number')"

  scope(
    :under_radical,
    -> (number) {
      where(kind: :character)
        .where("#{RADICAL_NUMBER_SQL} ~ '^[0-9]+$'")
        .where("#{RADICAL_NUMBER_SQL}::int = ?", number.to_i)
    }
  )
  scope :unrestricted, -> { where(restricted: false) }
  scope :unprompted, -> { where(UNPROMPTED_SQL) }
  scope :taiwan_preferred, -> { where(CHINA_SIDE_SQL) }

  def self.page_value_sql(key)
    "(CASE WHEN jsonb_exists(lexemes.data, '#{PAGE_KEY}') THEN lexemes.data -> '#{PAGE_KEY}' ->> '#{key}' " \
      "ELSE lexemes.data ->> '#{key}' END)"
  end

  UNPROMPTED_SQL = <<~SQL
    lexemes.id NOT IN (
      SELECT pages.id FROM lexemes pages
      WHERE pages.sources ?| ARRAY[#{PAGE_SOURCES.map { |source| "'#{source}'" }.join(", ")}]
      AND NOT pages.data ? '#{PAGE_KEY}'
      AND (
        pages.data->>'domain' = '#{INTIMATE_TOPIC}'
        OR pages.data->'placements' @> '[{"domain": "#{INTIMATE_TOPIC}"}]'
        OR pages.data->>'register' = '#{VULGAR}'
        OR pages.data->>'insult' = 'true'
      )
    )
  SQL
    .squish

  PAGE_ORIGIN_SQL = page_value_sql("origin").freeze
  PAGE_TIER_SQL = page_value_sql("tier").freeze

  scope :with_page_side, -> { where("jsonb_exists(lexemes.data, :key)", key: PAGE_KEY) }
  scope(
    :page_headlines,
    -> {
      where(kind: DICTIONARY_KINDS)
        .where
        .not("jsonb_exists(lexemes.data, :key)", key: PAGE_KEY)
        .where("jsonb_exists_any(lexemes.sources, array[:pages])", pages: PAGE_SOURCES)
    }
  )

  MATCHING_SQL = (["lexemes.text"] +
    Locales::STORED.map { |key| "lexemes.meanings ->> '#{key}'" } +
    Locales::STORED.map { |key| "lexemes.data -> '#{PAGE_KEY}' -> 'meanings' ->> '#{key}'" })
    .map { |column| "#{column} ILIKE :q" }
    .join(" OR ")
    .freeze

  scope :matching, -> (query) { where(MATCHING_SQL, q: "%#{sanitize_sql_like(query.to_s)}%") }

  VOICED_SENTENCE_SQL = "lexemes.kind = :kind AND NOT lexemes.restricted AND lexemes.data ? 'audio'"

  scope :voiced_sentences, -> { where(VOICED_SENTENCE_SQL, kind: kinds.fetch("sentence")) }

  VISIBLE_SQL = <<~SQL
    lexemes.kind <> #{kinds[:sentence]}
    OR NOT EXISTS (
      SELECT 1 FROM lexeme_content_sources lcs WHERE lcs.lexeme_id = lexemes.id
    )
    OR EXISTS (
      SELECT 1 FROM lexeme_content_sources lcs
      WHERE lcs.lexeme_id = lexemes.id AND lcs.content_source_id IN (%s)
    )
  SQL
    .squish

  scope(
    :visible_to,
    -> (user) {
      ids = ContentSource.visible_ids_for(user)
      list = ids.presence || [0]
      scope = where(Arel.sql(format(VISIBLE_SQL, list.map(&:to_i).join(","))))
      user&.restricted_access? ? scope : scope.where(restricted: false)
    }
  )

  def self.index_by_spelling(texts, preference: kinds.keys)
    texts = Array(texts).map(&:to_s).uniq
    twins = texts.index_with { |text| Huayu::VariantForms.tai_twins(text) }
    ranks = preference.map(&:to_s)
    found = where(text: (texts + twins.values.flatten).uniq)
      .group_by(&:text)
      .transform_values { |rows| rows.min_by { |row| ranks.index(row.kind) || ranks.size } }

    texts.each_with_object({}) do |text, index|
      lexeme = found[text] || found.values_at(*twins[text]).compact.first
      index[text] = lexeme if lexeme
    end
  end

  def self.visibility_key(user)
    [
      user&.restricted_access? ? "all" : "open",
      ContentSource.visible_ids_for(user).sort.join("-")
    ].join(":")
  end

  ATTRIBUTABLE_KINDS = %w[sentence].freeze

  def attributable?
    ATTRIBUTABLE_KINDS.include?(kind)
  end

  PRONOUNCEABLE_KINDS = %w[word character].freeze

  def pronounceable?
    PRONOUNCEABLE_KINDS.include?(kind) && readings["pinyin"].present?
  end

  LEVEL_INDEX_SQL = "lexemes.level_index"
  FREQ_RANK_SQL = "lexemes.freq_rank"
  CHINA_SIDE_SQL = <<~SQL
    lexemes.id NOT IN (
      SELECT china.id FROM lexemes taiwan
      JOIN lexemes china
        ON china.text = COALESCE(taiwan.data->'#{PAGE_KEY}'->>'china', taiwan.data->>'china') AND china.id <> taiwan.id
      WHERE COALESCE(taiwan.data->'#{PAGE_KEY}'->>'china_everyday', taiwan.data->>'china_everyday') = 'false'
    )
  SQL
    .squish
  MOE_INDEX_SQL = "lexemes.moe_index"

  CURRICULUM_ORDER = %i[level_index freq_rank moe_index text].freeze
  FREQUENCY_ORDER = %i[freq_rank moe_index text].freeze

  scope(:curriculum_order, -> { order(*CURRICULUM_ORDER) })
  scope(:frequency_order, -> { order(*FREQUENCY_ORDER) })

  scope(:at_level, -> (grade) { where(level_index: grade.to_i) })
  scope(:up_to_level, -> (grade) { where(level_index: ..grade.to_i) })

  before_save(
    :rebuild_search_text,
    if: -> {
      will_save_change_to_text? ||
        will_save_change_to_readings? ||
        will_save_change_to_meanings? ||
        will_save_change_to_data?
    }
  )

  before_save(:assign_tier, if: -> { will_save_change_to_text? || will_save_change_to_kind? })

  UNGATED_KINDS = %w[radical].freeze

  def assign_tier
    return self.tier = Huayu::CharacterTiers::COMMON if UNGATED_KINDS.include?(kind)

    self.tier = Huayu::CharacterTiers.text_tier(text) || Huayu::CharacterTiers::RARE
  end

  def rebuild_search_text
    return self.search_text = nil if sentence?

    self.search_text = Huayu::ReadingForms.search_bag(
      text: text,
      readings: heard_readings,
      meanings: meanings.values + (page_side? ? page_meanings.values : []),
      hokkien: data["hokkien"]
    )
  end

  def dictionary_kind? = DICTIONARY_KINDS.include?(kind&.to_sym)

  def dictionary_word?
    return false unless dictionary_kind?
    return true if sources.any? { |tag| tag.start_with?(*DICTIONARY_SOURCES) }

    persisted? && (senses.loaded? ? senses.any? : senses.exists?)
  end

  def page_side? = data[PAGE_KEY].is_a?(Hash)

  def page_headline? = dictionary_kind? && !page_side? && sources.intersect?(PAGE_SOURCES)

  def page_source = (data[PAGE_KEY]["source"] if page_side?)

  def page_meanings = page_side? ? data[PAGE_KEY].fetch("meanings", {}) : meanings

  def page_gloss?(key, value)
    return false unless page_side? && value.to_s.strip.present?

    data[PAGE_KEY].fetch("meanings", {})[key.to_s].to_s.strip == value.to_s.strip
  end

  def self.page_gloss_sql(key)
    "(lexemes.data -> '#{PAGE_KEY}' -> 'meanings' ->> #{connection.quote(key.to_s)})"
  end

  def page_meaning(locale = I18n.locale)
    value = Locales.pick(page_meanings, locale).presence || page_meanings.values.find(&:present?)
    value.is_a?(Array) ? value.join("; ") : value
  end

  def spelled_pinyin(reading = readings) = Huayu::PinyinSpelling.call(text, spoken(reading).to_h["pinyin"])

  def spoken(reading = readings) = Huayu::SpokenTones.call(text, reading)

  def heard_readings = (reading_set + reading_set.map { |reading| Huayu::SpokenTones.yi_bu(text, reading) }).uniq

  def spoken_set = reading_set.map { |reading| spoken(reading) }

  def page_readings(rule: :surface)
    reading = page_side? ? data[PAGE_KEY].fetch("readings", {}) : readings
    (rule == :yi_bu) ? Huayu::SpokenTones.yi_bu(text, reading) : spoken(reading)
  end

  def page_value(key) = page_side? ? data[PAGE_KEY][key.to_s] : data[key.to_s]

  def page_note(locale = I18n.locale) = Locales.pick(page_value("note"), locale)

  def page_taiwan_only? = page_value("taiwan_only") == true

  def page_register = page_value("register")

  def page_insult? = page_value("insult") == true

  def page_topics
    LABELED_TOPICS & [data["domain"], *Array(data["placements"]).map { |row| row["domain"] }]
  end

  def intimate_or_rude? = page_topics.include?(INTIMATE_TOPIC) || page_register == VULGAR || page_insult?

  def page_origin = page_value("origin")

  def reading(system = nil)
    return readings if system.nil?

    spoken[system.to_s]
  end

  def note(locale = I18n.locale) = Locales.pick(data["note"], locale)

  POINTER_RARE_SHARE = 5.0

  def pointer_equivalents = Array(data["equivalents"])

  def pointer_mark
    return "china" if data["china"]

    data["share"].to_f < POINTER_RARE_SHARE ? "almost_unused" : "rare"
  end

  def meaning(locale = I18n.locale)
    return Locales.sentence(meanings, locale) if sentence?

    value = Locales.pick(meanings, locale).presence || meanings.values.find(&:present?)
    value.is_a?(Array) ? value.join("; ") : value
  end

  def containing_words
    containers.where(kind: :word)
  end

  def reading_set
    data["readings"].presence || [readings.presence].compact
  end

  def headline_zhuyin = spoken_set.filter_map { |reading| reading["zhuyin"].presence }.first

  def senses_for_main_reading
    main = readings["pinyin"].presence
    return senses.to_a if main.nil?

    senses.select { |sense| sense.reading.blank? || sense.reading == main }.presence || senses.to_a
  end

  def words_for_reading(pinyin)
    Lexeme.where(kind: :word).where(id: parent_links.where(reading: pinyin).select(:parent_id))
  end

  def add_source(tag)
    return if sources.include?(tag)

    self.sources = sources + [tag]
  end

  private

  def remember_placements
    @decks_holding = CollectionItem.where(lexeme_id: id).distinct.pluck(:collection_id)
  end

  def tidy_decks
    Lexemes::Removal.tidy(self.class.connection.raw_connection, decks: @decks_holding.to_a, entries: [[kind, text]])
  end

  def assign_public_id
    return unless PUBLIC_ID_KINDS.include?(kind&.to_sym)
    return if public_id.present?

    self.public_id = SecureRandom.uuid_v7
  end

  def attributed_material_has_a_source
    return unless attributable?
    return if lexeme_content_sources.any? || content_sources.any?

    errors.add(:content_sources, :blank)
  end
end
