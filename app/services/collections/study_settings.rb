# frozen_string_literal: true

module Collections
  class StudySettings
    KEYS = %w[facets scope examples].freeze
    SCOPES = %w[cards cards_and_characters characters].freeze
    DEFAULT_SCOPE = "cards"
    CHARACTERS_ONLY = "characters"
    FACETS = Study::CardSet::SESSION_FACETS
    DEFAULT_FACETS = %w[recognition production].freeze
    FALLBACK_FACETS = %w[recognition].freeze

    def self.applicable_facets(scope)
      return FACETS unless scope == CHARACTERS_ONLY

      FACETS & Lexemes::Facets.declared("character")
    end

    def self.build(facets: nil, scope: nil, examples: nil)
      scope = SCOPES.include?(scope.to_s) ? scope.to_s : DEFAULT_SCOPE
      chosen = FACETS & Array(facets).map(&:to_s)
      kept = chosen & applicable_facets(scope)
      fell_back = chosen.any? && kept.empty?

      new(
        {
          "facets" => fell_back ? FALLBACK_FACETS : kept,
          "scope" => scope,
          "examples" => ActiveModel::Type::Boolean.new.cast(examples) != false
        },
        fell_back:
      )
    end

    def initialize(settings, fell_back: false)
      @settings = settings.to_h.stringify_keys
      @fell_back = fell_back
    end

    def facets = Array(@settings["facets"]).map(&:to_s) & LexemeMemory.facets.keys

    def scope = SCOPES.include?(@settings["scope"]) ? @settings["scope"] : DEFAULT_SCOPE

    def examples? = @settings["examples"] != false

    def fell_back? = @fell_back

    def chosen_facets = facets.presence || DEFAULT_FACETS

    def applicable_facets = self.class.applicable_facets(scope)

    def effective_facets = (FACETS & chosen_facets & applicable_facets).presence || FALLBACK_FACETS

    def to_h
      {
        "facets" => facets.presence,
        "scope" => (scope unless scope == DEFAULT_SCOPE),
        "examples" => (false unless examples?)
      }.compact
    end

    def merged_into(settings) = settings.to_h.except(*KEYS).merge(to_h)
  end
end
