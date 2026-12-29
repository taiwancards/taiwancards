# frozen_string_literal: true

module SentencesHelper
  CREDITED_SOURCES = %w[mnd_safety_guide].freeze

  def credited_sources(sources)
    sources.select { |source| CREDITED_SOURCES.include?(source.slug) }
  end

  def scheme_level_label(scheme, level)
    return level unless scheme.to_s == "freq"
    return level if level.start_with?("+")

    t("sentences.top_n", n: level)
  end
end
