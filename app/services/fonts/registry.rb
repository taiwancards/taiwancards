# frozen_string_literal: true

module Fonts
  module Registry
    SOURCE = Rails.root.join("config/han_fonts.yml")
    BUILDS = Rails.root.join("config/han_font_builds.json")
    PAGE_CHARACTERS = Rails.root.join("config/han_page_characters.txt")
    DEFAULT = "tw_kai"
    CATEGORIES = %w[reading beauty].freeze

    module_function

    def all
      @all ||= YAML.safe_load_file(SOURCE).map { |entry| Typeface.new(**entry.symbolize_keys) }.freeze
    end

    def ids = all.map(&:id)

    def find(id) = all.find { |typeface| typeface.id == id }

    def default = find(DEFAULT)

    def resolve(id) = find(id) || default

    def in_category(category) = all.select { |typeface| typeface.category == category }

    def page_characters = PAGE_CHARACTERS.read.strip.chars

    def builds
      @builds ||= BUILDS.exist? ? JSON.parse(BUILDS.read).freeze : {}.freeze
    end

    def record_build(id, details)
      @builds = builds.merge(id => details).sort.to_h.freeze
      BUILDS.write("#{JSON.pretty_generate(@builds)}\n")
    end
  end
end
