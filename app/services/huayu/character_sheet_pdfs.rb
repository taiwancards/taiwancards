# frozen_string_literal: true

module Huayu
  module CharacterSheetPdfs
    MANIFEST = "huayu/character_sheet_pdfs.json"
    DATA = JsonData.new(MANIFEST)
    MOUNT = "sheets"
    COLUMNS = %w[radical sentence].freeze
    VARIANTS = %w[zhuyin pinyin].freeze

    module_function

    def readings(level, locale = I18n.locale) = urls(level, locale).keys

    def urls(level, locale = I18n.locale)
      files = DATA.value.dig(level.to_s, locale.to_s) || {}
      files.slice(*VARIANTS).transform_values { |row| SharedAssets.url_for(MOUNT, row.fetch("file")) }
    end
  end
end
