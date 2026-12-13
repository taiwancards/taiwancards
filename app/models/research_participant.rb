# frozen_string_literal: true

class ResearchParticipant < ApplicationRecord
  EDITIONS = %w[tw cn].freeze
  TAIWAN_PLACES = %w[
    臺北市
    新北市
    基隆市
    桃園市
    新竹市
    新竹縣
    苗栗縣
    臺中市
    彰化縣
    南投縣
    雲林縣
    嘉義市
    嘉義縣
    臺南市
    高雄市
    屏東縣
    宜蘭縣
    花蓮縣
    臺東縣
    澎湖縣
    金門縣
    連江縣
    abroad
  ]
    .freeze
  MAINLAND_PLACES = %w[
    北京市
    天津市
    河北省
    山西省
    内蒙古自治区
    辽宁省
    吉林省
    黑龙江省
    上海市
    江苏省
    浙江省
    安徽省
    福建省
    江西省
    山东省
    河南省
    湖北省
    湖南省
    广东省
    广西壮族自治区
    海南省
    重庆市
    四川省
    贵州省
    云南省
    西藏自治区
    陕西省
    甘肃省
    青海省
    宁夏回族自治区
    新疆维吾尔自治区
    hk_mo_tw
    abroad
  ]
    .freeze
  PARENT_ORIGINS = %w[taiwan china hk_macau southeast_asia other skip].freeze
  AGES = %w[under18 18-24 25-29 30-34 35-39 40-44 45-49 50-54 55-59 60-64 65+].freeze
  AGE_GROUPS = {
    "young" => %w[18-24 25-29],
    "middle" => %w[30-34 35-39 40-44],
    "older" => %w[45-49 50-54 55-59 60-64 65+]
  }.freeze

  STAYS = %w[never under1 1-3 over3].freeze
  GENDERS = %w[female male other skip].freeze

  BACKGROUND = {
    "tw" => {
      "age" => AGES,
      "grew_up" => TAIWAN_PLACES,
      "lives_in" => TAIWAN_PLACES,
      "father" => PARENT_ORIGINS,
      "mother" => PARENT_ORIGINS,
      "home_languages" => %w[taiwanese hakka indigenous cantonese southeast_asian english japanese other mandarin_only],
      "china_stay" => STAYS,
      "china_apps" => %w[rarely sometimes daily],
      "text_work" => %w[yes no],
      "gender" => GENDERS
    }.freeze,
    "cn" => {
      "age" => AGES,
      "grew_up" => MAINLAND_PLACES,
      "outside_stay" => STAYS,
      "taiwan_media" => %w[rarely sometimes often],
      "text_work" => %w[yes no],
      "gender" => GENDERS
    }.freeze
  }.freeze
  LISTS = %w[home_languages].freeze
  REQUIRED = {"tw" => %w[age grew_up china_stay].freeze, "cn" => %w[age grew_up outside_stay].freeze}.freeze
  COMMENT_LIMIT = 5000
  SOURCE_CODE = /\A[A-Za-z0-9_-]{1,32}\z/

  has_many :ratings, class_name: "ResearchRating", dependent: :delete_all, inverse_of: :participant

  has_secure_token :token, length: 24

  validates :edition, inclusion: {in: EDITIONS}

  def self.answers(given, edition)
    return [{}, []] unless given.respond_to?(:to_h)

    questions = BACKGROUND.fetch(edition)
    kept = {}
    cleared = []
    given.to_h.each do |name, value|
      name = name.to_s
      allowed = questions[name]
      next if allowed.nil?

      if value.blank?
        cleared << name
        next
      end

      chosen = LISTS.include?(name) ? Array(value).map(&:to_s).uniq & allowed : allowed.find { |option|
        option == value.to_s
      }
      kept[name] = chosen if chosen.present?
    end

    [kept, cleared]
  end

  def self.source_code(value) = value.is_a?(String) && value.match?(SOURCE_CODE) ? value : nil

  def self.age_group(age) = AGE_GROUPS.find { |_, ages| ages.include?(age) }&.first

  def answer!(given)
    kept, cleared = self.class.answers(given, edition)
    return if kept.empty? && cleared.empty?

    self.class.where(id:).update_all(
      [
        "background = (background || CAST(? AS jsonb)) - CAST(? AS text[]), updated_at = ?",
        kept.to_json,
        "{#{cleared.join(",")}}",
        Time.current
      ]
    )
    reload
  end

  def remark!(text) = update!(comment: text.to_s.strip.first(COMMENT_LIMIT).presence)

  def finish!(batch)
    self
      .class
      .where(id:, batches_done: batch.to_i - 1)
      .update_all(["batches_done = batches_done + 1, updated_at = ?", Time.current])
    reload
  end

  def leave_contact!
    self.class.where(id:, contact_left: false).where("batches_done > 0").update_all(contact_left: true) == 1
  end

  def consent! = consented_at || update!(consented_at: Time.current)

  def consented? = consented_at.present?

  def next_batch = batches_done + 1

  def age_group = self.class.age_group(background["age"])

  def adult? = background["age"].present? && background["age"] != "under18"
end
