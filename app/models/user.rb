# frozen_string_literal: true

class User < ApplicationRecord
  include Preferenced
  include ReminderSchedule

  DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file"
  DRIVE_CONSENT_SCOPE = "email,profile,#{DRIVE_SCOPE}".freeze

  has_secure_password

  encrypts :google_refresh_token
  encrypts :google_access_token

  has_many :activity_events, dependent: :delete_all
  has_many :user_days, dependent: :delete_all
  has_many :pronunciation_attempts, dependent: :delete_all
  has_many :pronunciation_recordings, dependent: :delete_all
  has_many :syllable_skills, dependent: :delete_all
  has_many :lexeme_reviews, dependent: :delete_all
  has_many :lexeme_memories, dependent: :delete_all
  has_many :reading_texts, dependent: :destroy
  has_many :scans, dependent: :delete_all
  has_many :collections, dependent: :destroy
  has_many :collection_groups, dependent: :delete_all
  has_many :deck_shares, dependent: :delete_all
  has_many :deck_share_acceptances, dependent: :delete_all
  has_many :newsletter_deliveries, dependent: :delete_all
  has_many :reminder_deliveries, dependent: :delete_all
  has_many :mail_events, dependent: :nullify
  has_many :mail_links, dependent: :delete_all
  has_many :course_completions, dependent: :delete_all
  has_many :course_feedbacks, dependent: :delete_all
  has_many :graded_completions, dependent: :delete_all
  has_many :exercise_answers, dependent: :delete_all
  has_many :placement_tests, dependent: :destroy
  has_many :study_plans, dependent: :destroy
  has_one :voice_profile, dependent: :destroy

  normalizes :email, with: -> (email) { email.to_s.strip.downcase }
  normalizes :google_email, with: -> (email) { email.to_s.strip.downcase.presence }

  MAILING_COLUMNS = {"reminders" => "reminders_off_at", "newsletter" => "newsletter_unsubscribed_at"}.freeze

  attr_accessor :mailing_source

  before_save :settle_admin
  before_destroy :forget_mail_journal, prepend: true
  after_create_commit :log_mailing_signup
  after_update_commit :log_mailing_changes
  after_destroy_commit :withdraw_google_grant
  after_destroy_commit :forget_sign_in_codes

  validates :email, presence: true, uniqueness: {case_sensitive: false}, format: {with: URI::MailTo::EMAIL_REGEXP}
  validates :password, length: {minimum: 8}, allow_nil: true
  validates :locale, inclusion: {in: -> (_) { I18n.available_locales.map(&:to_s) }}
  validates :han_font, inclusion: {in: -> (_) { Fonts::Registry.ids }}, if: :han_font_changed?
  validates :time_zone, inclusion: {in: -> (_) { TZInfo::Timezone.all_identifiers }}, allow_nil: true

  generates_token_for :email_verification, expires_in: 2.days do
    email
  end

  def self.known_to_google(auth)
    address = auth.info.email.to_s.strip.downcase
    user = find_by(google_uid: auth.uid) || find_by(google_email: address) || find_by(email: address)
    user || (find_by(email: owner_email) if owner_google_emails.include?(address))
  end

  def self.for_google(auth, locale: nil)
    user = known_to_google(auth)
    user ||= new(
      email: auth.info.email,
      name: auth.info.name,
      password: SecureRandom.base58(24),
      locale: locale.presence || I18n.default_locale.to_s
    )
    user.assign_google(auth)
    user.email_verified_at ||= Time.current
    user.save!
    user
  end

  def self.known_by_email(address)
    find_by(email: address) || find_by(google_email: address)
  end

  def self.for_email(address, locale: nil)
    known = known_by_email(address)
    return known.tap { |user| user.update!(email_verified_at: Time.current) unless user.verified? } if known

    create!(
      email: address,
      password: SecureRandom.base58(24),
      locale: locale.presence || I18n.default_locale.to_s,
      email_verified_at: Time.current
    )
  rescue ActiveRecord::RecordNotUnique
    known_by_email(address) || raise
  end

  def font = Fonts::Registry.resolve(han_font)

  def zone = time_zone && ActiveSupport::TimeZone[time_zone]

  def previous_zone = previous_time_zone && ActiveSupport::TimeZone[previous_time_zone]

  def move_to(zone)
    return if zone == time_zone

    update(time_zone: zone, previous_time_zone: time_zone || Time.zone_default.tzinfo.name)
  end

  def assign_google(auth)
    self.google_uid = auth.uid
    self.google_email = auth.info.email
    credentials = auth.credentials
    self.google_refresh_token = credentials.refresh_token if credentials.refresh_token.present?
    self.google_access_token = credentials.token
    self.google_token_expires_at = credentials.expires_at ? Time.zone.at(credentials.expires_at) : nil
    self.google_scopes = widened_google_scopes(credentials.scope)
  end

  def link_google!(auth)
    assign_google(auth)
    save!
  end

  def google_linked?
    google_uid.present?
  end

  def drive_linked?
    google_refresh_token.present? && google_scopes.to_s.split.include?(DRIVE_SCOPE)
  end

  def widened_google_scopes(granted)
    (google_scopes.to_s.split | granted.to_s.split).sort.join(" ").presence
  end

  def verified?
    email_verified_at.present?
  end

  def newsletter? = newsletter_unsubscribed_at.nil?

  alias newsletter newsletter?

  def newsletter=(value)
    wanted = ActiveModel::Type::Boolean.new.cast(value)
    self.newsletter_unsubscribed_at = wanted ? nil : (newsletter_unsubscribed_at || Time.current)
  end

  def reminders? = reminders_off_at.nil?

  alias reminders reminders?

  def reminders=(value)
    wanted = ActiveModel::Type::Boolean.new.cast(value)
    self.reminders_off_at = wanted ? nil : (reminders_off_at || Time.current)
  end

  def unsubscribe!(at: Time.current, source: "email_link")
    return if newsletter_unsubscribed_at

    self.mailing_source = source
    update!(newsletter_unsubscribed_at: at)
  end

  def display_name
    name.presence || email
  end

  def self.owner_google_emails = ENV["ADMIN_GOOGLE_EMAIL"].to_s.downcase.split(",").map(&:strip).compact_blank

  def self.owner_google_email = owner_google_emails.first

  def self.owner_email = ENV["ADMIN_EMAIL"].to_s.strip.downcase.presence

  DEV_LOGIN_OFF = "off"

  def self.signed_in_by_default?
    Rails.env.development? && ENV["DEV_LOGIN"] != DEV_LOGIN_OFF && !Site.exporting? && !Offline.rendering?
  end

  def self.default_owner
    return nil unless signed_in_by_default?

    find_by(email: owner_email) || order(:id).first
  end

  def default_owner?
    return false unless self.class.signed_in_by_default?
    return @default_owner if defined?(@default_owner)

    @default_owner = self == self.class.default_owner
  end

  def admin?
    return true if default_owner?

    return false unless self.class.owner_google_emails.include?(google_email)

    self.class.owner_email.nil? || email == self.class.owner_email
  end

  def restricted_access?
    restricted_content?
  end

  SEEN_THROTTLE = 15.minutes
  VISIT_GAP = 30.minutes
  COUNTRY_CODE = /\A[A-Z]{2}\z/
  UNKNOWN_COUNTRIES = %w[XX T1].freeze

  def seen!(now = Time.current, country: nil)
    return if last_seen_at && now - last_seen_at < SEEN_THROTTLE

    visit = last_seen_at.nil? || now - last_seen_at > VISIT_GAP ? 1 : 0
    place = country.to_s.upcase
    place = nil unless place.match?(COUNTRY_CODE) && UNKNOWN_COUNTRIES.exclude?(place)
    self.class.where(id: id).update_all(
      ["last_seen_at = ?, visits_count = visits_count + ?, country = COALESCE(?, country)", now, visit, place]
    )
    UserDay.record(self, at: now)
  rescue StandardError => e
    Rails.logger.warn("presence tracking failed: #{e.class}: #{e.message}")
  end

  MAX_MOBILE_TABS = 4
  ZHUYIN_POSITIONS = %w[right over].freeze
  TEXT_DIRECTIONS = %w[horizontal vertical].freeze
  GOALS = %w[tocfl classes guided].freeze

  preference :zhuyin_position, one_of: ZHUYIN_POSITIONS
  preference :text_direction, one_of: TEXT_DIRECTIONS
  preference :goal, one_of: GOALS, allow_nil: true
  preference :signup_from
  preference :language_chosen
  preference :adult_confirmed_at
  preference :entry_door, one_of: Onboarding::Entry::DOORS, allow_nil: true
  preference :door_reached_at
  preference :starter_skipped_at

  def language_chosen? = language_chosen.present?

  def adult? = adult_confirmed_at.present?

  def confirm_adult!
    return if adult?

    store_prefs(adult_confirmed_at: Time.current.iso8601)
  end

  def reach_door!(door)
    return if entry_door.nil? || entry_door != door.to_s || door_reached_at.present?

    store_prefs(door_reached_at: Time.current.iso8601)
  end

  def language_step? = !language_chosen? && !start_chosen?

  def setup_pending? = !goal_chosen? || (!start_chosen? && Onboarding::Start::OPTIONAL_FOR.exclude?(goal))

  def choose_language!(code)
    store_prefs({language_chosen: true}, {locale: code})
  end

  def goal_chosen?
    goal.present?
  end

  def mobile_tabs
    Array(prefs["mobile_tabs"]).map(&:to_s)
  end

  def mobile_tabs=(value)
    write_prefs("mobile_tabs" => Array(value).compact_blank.map(&:to_s).first(MAX_MOBILE_TABS))
  end

  def vertical_text?
    text_direction == "vertical"
  end

  MAX_MISSES = 99

  def phonetic_misses
    Hash(prefs["phonetic_misses"]).transform_values(&:to_i)
  end

  def record_phonetic_misses!(counts)
    fresh = Hash(counts).transform_keys(&:to_s).transform_values { |value| value.to_i.clamp(0, MAX_MISSES) }
    merged = phonetic_misses.merge(fresh) { |_key, old, new| (old + new).clamp(0, MAX_MISSES) }
    update!(prefs: prefs.merge("phonetic_misses" => merged.reject { |_key, value| value.zero? }))
  end

  MAX_LISTENING_ANSWERS = 9999

  preference :listening_set, one_of: Huayu::ListeningDrill::SETS, allow_nil: true

  def listening_results
    Hash(prefs["listening_results"])
  end

  def record_listening_round!(set, results)
    self.listening_set = set
    merged = listening_results.merge(results) do |_contrast, old, new|
      old.zip(new).map { |before, now| (before + now).clamp(0, MAX_LISTENING_ANSWERS) }
    end

    write_prefs("listening_results" => merged)
    save!
  end

  MAX_CHARACTER_PARTS_ANSWERS = 9999

  def character_parts_results
    Hash(prefs["character_parts_results"])
  end

  def record_character_parts_round!(mode, level, counts)
    merged = character_parts_results.deep_merge(mode => {level.to_s => counts}) do |_key, old, new|
      old.zip(new).map { |before, now| (before + now).clamp(0, MAX_CHARACTER_PARTS_ANSWERS) }
    end

    write_prefs("character_parts_results" => merged)
    save!
  end

  KEPT_ON_RESET = %w[
    locale
    zhuyin_position
    text_direction
    mobile_tabs
    goal
    signup_from
    language_chosen
    entry_door
    door_reached_at
    adult_confirmed_at
  ]
    .freeze

  LEVELS = %w[zero phonetics 1 2 3 4 5 6 7].freeze
  START_LEVELS = %w[zero phonetics zhuyin characters experienced].freeze
  MAX_PRACTICE_RUNS = 9999

  preference :start_level, one_of: START_LEVELS, allow_nil: true

  def level
    stored = prefs["level"].to_s
    return stored if LEVELS.include?(stored)

    start_level == "phonetics" ? "phonetics" : LEVELS.first
  end

  def level=(value)
    chosen = value.to_s.presence_in(LEVELS) || LEVELS.first
    return if prefs["level"] == chosen

    write_prefs("level" => chosen, "level_set_at" => Time.current.iso8601)
  end

  def level_set_at = prefs["level_set_at"].presence&.then { |stamp| Time.zone.parse(stamp) }

  def skip_hint_at = prefs["skip_hint_at"].presence&.then { |stamp| Time.zone.parse(stamp) }

  def skip_hint_at=(time)
    write_prefs("skip_hint_at" => time.iso8601)
  end

  def level_grade
    Integer(level, exception: false) || 0
  end

  def beginner?
    level_grade.zero? && %w[characters experienced].exclude?(start_level)
  end

  def start_chosen?
    start_level.present?
  end

  def choose_start(level)
    self.start_level = level
    self.level = "phonetics" if start_level == "phonetics" && level_grade.zero?
  end

  def zhuyin_mastery
    Hash(prefs["zhuyin_mastery"])
  end

  def update_zhuyin_mastery!(mastery)
    update!(prefs: prefs.merge("zhuyin_mastery" => mastery))
  end

  def practice_runs
    Hash(prefs["practice_runs"]).transform_values(&:to_i)
  end

  def record_practice_run!(kind)
    key = kind.to_s
    merged = practice_runs.merge(key => (practice_runs[key].to_i + 1).clamp(0, MAX_PRACTICE_RUNS))
    update!(prefs: prefs.merge("practice_runs" => merged))
  end

  private

  def forget_mail_journal = mail_events.anonymize!

  def withdraw_google_grant = Google::GrantRevocation.call(self)

  def forget_sign_in_codes = SignInCode.where(email: [email, google_email].compact).delete_all

  def settle_admin
    self.admin = admin?
  end

  def log_mailing_signup
    MAILING_COLUMNS.each do |list, column|
      MailEvent.log(self, list:, event: self[column] ? "unsubscribed" : "subscribed", source: "signup", at: created_at)
    end
  end

  def log_mailing_changes
    MAILING_COLUMNS.each do |list, column|
      next unless saved_change_to_attribute?(column)

      MailEvent.log(
        self,
        list:,
        event: self[column] ? "unsubscribed" : "subscribed",
        source: mailing_source || "profile"
      )
    end

    log_reminder_schedule
    self.mailing_source = nil
  end
end
