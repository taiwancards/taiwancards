# frozen_string_literal: true

class EverydayController < ApplicationController
  include AgeConfirmation

  allow_unauthenticated_access
  publicly_cacheable
  SORTS = %w[category freq difficulty].freeze
  ORDER = {
    rank: "(lexemes.data->>'rank')::int NULLS LAST",
    tier: "#{Lexeme::PAGE_TIER_SQL}::int NULLS LAST",
    difficulty: "(lexemes.data->>'difficulty')::int NULLS LAST",
    freq: "(lexemes.data->>'freq_rank')::int NULLS LAST"
  }.freeze
  PLACEMENTS_SQL = "lexemes.data->'placements'"
  ONLY_INTIMATE_SQL = <<~SQL
    #{PLACEMENTS_SQL} @> '[{"domain": "#{Lexeme::INTIMATE_TOPIC}"}]' AND jsonb_array_length(#{PLACEMENTS_SQL}) = 1
  SQL
    .squish
    .freeze

  def index
    return ask_age if intimate_area? && !adult?

    remember_adult_guest if intimate_area? && !authenticated?
    @collection = Collection.curated.find_by(kind: :everyday)
    @domains = Huayu::TaiwanEverydayImporter::DOMAINS
    @origins = Huayu::TaiwanEverydayImporter::ORIGINS
    @area = params[:area].presence_in(@domains)
    @origin = params[:origin].presence_in(@origins)
    @tag = params[:tag].presence
    @sort = params[:sort].presence_in(SORTS) || SORTS.first
    @counts = domain_counts
    @lexemes = filtered
    @tags = available_tags
    @sections = sectioned
    @samples = landing_samples
  end

  helper_method :default_deck_name

  def default_deck_name
    parts = [t("everyday.title")]
    parts << t("everyday.domains.#{@area}") if @area
    parts << t("everyday.origins.#{@origin.to_s.tr("-", "_")}") if @origin
    parts << t("everyday.tags.#{@tag}", default: @tag) if @tag
    parts.join(" · ")
  end

  private

  def intimate_area? = params[:area] == Lexeme::INTIMATE_TOPIC

  def publicly_cacheable? = super && !intimate_area?

  def ask_age
    @under_age = params[:age] == "under"
    response.headers["X-Robots-Tag"] = "noindex"
    render(:age, formats: :html)
  end

  def base_scope
    return Lexeme.none if @collection.nil?

    @collection.lexemes.visible_to(current_user)
  end

  def domain_counts
    ContentCache.fetch("everyday/domains", Lexeme.visibility_key(current_user)) { count_domains }
  end

  def count_domains
    base_scope
      .reorder(nil)
      .select(
        Arel.sql("jsonb_array_elements(COALESCE(lexemes.data->'placements', '[]'::jsonb))->>'domain' AS domain_key")
      )
      .then { |inner| Lexeme.from(inner, :placed).group("placed.domain_key").count }
  end

  def filtered
    scope = base_scope
    scope = if @area
      scope.where("lexemes.data->'placements' @> ?", [{domain: @area}].to_json)
    else
      scope.where.not(ONLY_INTIMATE_SQL)
    end

    scope = scope.where("#{Lexeme::PAGE_ORIGIN_SQL} = ?", @origin) if @origin
    if @tag
      scope = scope.where("lexemes.data->'placements' @> ?", [{tag: @tag}.merge(@area ? {domain: @area} : {})].to_json)
    end

    scope.reorder(order_clause)
  end

  def placement_tags(lexeme) = tags_in(lexeme.data["placements"])

  def tags_in(placements)
    Array(placements)
      .select { |row| @area.nil? || row["domain"] == @area }
      .filter_map { |row| row["tag"].presence }
      .uniq
  end

  def order_clause
    keys = case @sort
    when "freq"
      [ORDER[:freq], ORDER[:difficulty]]
    when "difficulty"
      [ORDER[:difficulty]]
    else
      [ORDER[:rank], ORDER[:tier], ORDER[:difficulty]]
    end

    Arel.sql((keys + ["collection_items.position"]).join(", "))
  end

  def available_tags
    return [] if @area.nil?

    ContentCache.fetch("everyday/tags", @area, @origin.to_s, Lexeme.visibility_key(current_user)) { count_tags }
  end

  def count_tags
    scope = base_scope.where("lexemes.data->'placements' @> ?", [{domain: @area}].to_json)
    scope = scope.where("#{Lexeme::PAGE_ORIGIN_SQL} = ?", @origin) if @origin
    scope
      .reorder(nil)
      .pluck(Arel.sql(PLACEMENTS_SQL))
      .flat_map { |placements| tags_in(placements) }
      .tally
      .sort_by { |_, count| -count }
      .map(&:first)
  end

  def landing_samples
    return {} unless @area.nil? && @origin.nil?

    ContentCache.fetch("everyday/samples", Lexeme.visibility_key(current_user)) { collect_samples }
  end

  def collect_samples
    base_scope
      .unprompted
      .where("#{Lexeme::PAGE_TIER_SQL}::int = 1")
      .reorder(Arel.sql("collection_items.position"))
      .pluck(:text, Arel.sql(PLACEMENTS_SQL))
      .each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(text, placements), index|
        (domains_in(placements) - [Lexeme::INTIMATE_TOPIC]).each { |domain| index[domain] << text }
      end
      .transform_values { |texts| texts.first(3) }
  end

  def sectioned
    return nil if @area.nil? && @origin.nil?
    return [[nil, @lexemes.to_a]] unless @sort == "category"

    groups = Hash.new { |hash, key| hash[key] = [] }
    @lexemes.each do |lexeme|
      keys = @area ? placement_tags(lexeme) : placement_domains(lexeme) - [Lexeme::INTIMATE_TOPIC]
      keys = [nil] if keys.empty?
      keys.each { |key| groups[key] << lexeme }
    end

    groups.sort_by do |group, lexemes|
      [group.nil? ? 1 : 0, Lexeme::LABELED_TOPICS.include?(group) ? 1 : 0, -lexemes.size]
    end
  end

  def placement_domains(lexeme) = domains_in(lexeme.data["placements"])

  def domains_in(placements)
    Array(placements).filter_map { |row| row["domain"].presence }.uniq
  end
end
