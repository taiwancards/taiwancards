# frozen_string_literal: true

module Huayu
  module CourseCountries
    DATA = JsonData.new("huayu/course_countries.json", default: [], watch: true)
    FORMS = %w[from in to].freeze
    GROUPS = %w[top asia europe world].freeze
    ARTICLE = /\A(?:the|die|der|das|den)\s+/i

    module_function

    def for(locale)
      key = Locales.key(locale)
      Array(DATA.value)
        .each_with_index
        .map { |row, index| [entry(row, key), row["rank"], index] }
        .sort_by { |entry, rank, index| order(entry, rank, index) }
        .map(&:first)
    end

    def row(code) = Array(DATA.value).find { |candidate| candidate["code"] == code.to_s }

    def entry(row, key)
      english = name_of(row[Locales::DEFAULT])
      local = row[key]
      forms = local.is_a?(Hash) ? local.slice(*FORMS) : {}
      zhuyin, pinyin = SpokenTones.pair(row["zh"], row["zhuyin"], row["pinyin"])
      {
        "code" => row["code"],
        "group" => GROUPS.include?(row["group"]) ? row["group"] : GROUPS.last,
        "zh" => row["zh"],
        "zhuyin" => zhuyin.presence,
        "pinyin" => pinyin.presence,
        "en" => english,
        "name" => name_of(local) || english,
        **forms
      }.compact
    end

    def order(entry, rank, index)
      group = GROUPS.index(entry["group"])
      rank ? [group, 0, rank, index] : [group, 1, 0, alphabetical(entry["name"])]
    end

    def alphabetical(name)
      name.to_s.sub(ARTICLE, "").unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase
    end

    def name_of(value) = (value.is_a?(Hash) ? value["name"] : value).presence
  end
end
