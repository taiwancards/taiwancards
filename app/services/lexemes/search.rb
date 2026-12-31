# frozen_string_literal: true

module Lexemes
  class Search
    LIMIT = 10
    CANDIDATES = 80
    KINDS = %w[character word collocation radical measure_word pointer].freeze

    EXACT = 0
    TONED = 1
    PARTIAL = 2
    PLAIN = 3
    HOKKIEN = 4
    PREFIX = 5
    MEANING = 6
    FUZZY = 7

    READING_TIERS = [TONED, PARTIAL, PLAIN].freeze
    LISTED_USAGE = 100_000.0
    OFFICIAL_WEIGHT = 3
    UNUSED = [].freeze

    WHOLE_GLOSS = 0
    WHOLE_WORD = 1
    PART = 2
    ASIDE = /[（(][^）)]*[）)]/
    GLOSS_BREAK = %r{[;,/；、，]}
    ARTICLE = /\A(?:to|the|an?) /

    Result = Data.define(:lexeme, :tier)

    Page = Data.define(:results, :truncated) do
      def any? = results.any?

      def empty? = results.empty?

      def each(&) = results.each(&)

      include Enumerable
    end

    def initialize(user: Current.user)
      @user = user
    end

    def call(query, limit: LIMIT, kinds: KINDS)
      parsed = Huayu::ReadingQuery.call(query)
      return Page.new(results: [], truncated: false) if parsed.raw.blank?

      @kinds = kinds
      @depth = [(limit / LIMIT.to_f).ceil, 1].max
      rows = candidates(parsed)
      return Page.new(results: [], truncated: false) if rows.empty?

      ranked = ranked(rows, parsed)
      Page.new(results: ranked.first(limit), truncated: ranked.length > limit)
    end

    def tier_for(lexeme, parsed)
      return EXACT if exact_texts(parsed).include?(lexeme.text)

      forms = forms_for(lexeme)
      if parsed.reading?
        return TONED if parsed.tones_given? && forms.intersect?(parsed.toned_tokens.to_set)

        if forms.intersect?(parsed.plain_tokens.to_set)
          return parsed.tones_partial? && tones_agree?(lexeme, parsed) ? PARTIAL : PLAIN
        end
      end

      return HOKKIEN if hokkien_hit?(lexeme, parsed)
      return PREFIX if parsed.han? && lexeme.text.start_with?(parsed.raw)
      return MEANING if meaning_hit?(lexeme, parsed)
      return FUZZY if parsed.han?

      nil
    end

    private

    def kinds
      @kinds ||= KINDS
    end

    def depth
      @depth ||= 1
    end

    def candidates(parsed)
      branches = build_branches(parsed)
      return [] if branches.empty?

      Lexeme.find_by_sql(branches.join("\nUNION ALL\n")).uniq(&:id)
    end

    def build_branches(parsed)
      branches = [branch("lexemes.text IN (:exact)", "lexemes.score NULLS LAST", 5, parsed)]

      tokens = parsed.tokens
      if tokens.any?
        branches <<
          branch(
            "lexemes.search_text IS NOT NULL AND string_to_array(lexemes.search_text, ' ') && ARRAY[:tokens]::text[]",
            "lexemes.score NULLS LAST",
            40 * depth,
            parsed
          )
      end

      if parsed.han?
        branches << branch("lexemes.text LIKE :prefix", "lexemes.score NULLS LAST", 20 * depth, parsed)
        branches << branch("lexemes.text % :raw", "similarity(lexemes.text, :raw) DESC", 10 * depth, parsed)
        branches << branch("lexemes.search_text LIKE :contains", "lexemes.score NULLS LAST", 40 * depth, parsed)
      elsif parsed.lower.length >= 2
        branches << branch("lexemes.search_text ~* :word", "lexemes.score NULLS LAST", 100 * depth, parsed)
        branches << branch("lexemes.search_text ILIKE :contains", "lexemes.score NULLS LAST", 25 * depth, parsed)
      end

      branches
    end

    def branch(condition, order, limit, parsed)
      ActiveRecord::Base.sanitize_sql_array(
        [
          "(SELECT lexemes.* FROM lexemes WHERE lexemes.kind IN (:kinds) " \
            "AND (:include_restricted OR lexemes.restricted = FALSE) AND (#{condition}) " \
            "ORDER BY #{order} LIMIT #{limit.to_i})",
          bindings(parsed)
        ]
      )
    end

    def exact_texts(parsed)
      [parsed.raw, *Huayu::VariantForms.tai_twins(parsed.raw)] |
        Huayu::VariantForms.new(user: @user).spellings(parsed.raw)
    end

    def bindings(parsed)
      {
        kinds: Lexeme.kinds.values_at(*kinds),
        include_restricted: @user&.restricted_access? || false,
        raw: parsed.raw,
        exact: exact_texts(parsed),
        prefix: "#{parsed.raw}%",
        contains: "%#{parsed.lower}%",
        word: "\\m#{Regexp.escape(parsed.lower)}\\M",
        tokens: parsed.tokens.map { |token| Huayu::ReadingForms.reading_token(token) }.presence || [""]
      }
    end

    def ranked(rows, parsed)
      scored = rows.map { |lexeme| [tier_for(lexeme, parsed), lexeme] }.reject { |tier, _| tier.nil? }
      usage = parsed.syllables.many? ? usage_order(scored) : {}
      scored
        .sort_by { |tier, lexeme|
          [
            tier,
            tier == MEANING ? closeness(lexeme, parsed) : WHOLE_GLOSS,
            lexeme.data.dig("med", "standard") ? 1 : 0,
            usage.fetch(lexeme.id, UNUSED),
            lexeme.score || Float::INFINITY,
            lexeme.text.length,
            kind_rank(lexeme),
            lexeme.text
          ]
        }
        .map { |tier, lexeme| Result.new(lexeme: lexeme, tier: tier) }
    end

    def usage_order(scored)
      variants = Huayu::VariantForms.new(user: @user)
      scored
        .filter_map { |tier, lexeme| lexeme if READING_TIERS.include?(tier) }
        .group_by { |lexeme| variants.family(lexeme.text) }
        .each_with_object({}) do |(family, rows), order|
          shared = [
            -rows.uniq(&:text).sum { |lexeme| usage_of(lexeme) } * (rows.any?(&:level_index) ? OFFICIAL_WEIGHT : 1),
            rows.filter_map(&:score).min || Float::INFINITY,
            family
          ]
          rows.each { |lexeme| order[lexeme.id] = [*shared, *variants.standing(lexeme.text)] }
        end
    end

    def usage_of(lexeme)
      listed = lexeme.freq_rank ? LISTED_USAGE / lexeme.freq_rank : 0
      lexeme.data["register_n"].to_i + listed
    end

    def kind_rank(lexeme)
      Lexeme.kinds.fetch(lexeme.kind.to_s, 9)
    end

    def forms_for(lexeme)
      @forms ||= {}
      @forms[lexeme.id] ||= lexeme
        .heard_readings
        .flat_map { |reading| Huayu::ReadingForms.reading_terms(reading["pinyin"], reading["zhuyin"]) }
        .compact_blank
        .to_set
    end

    def numbered_forms(lexeme)
      @numbered ||= {}
      @numbered[lexeme.id] ||= lexeme
        .heard_readings
        .filter_map { |reading| Huayu::ReadingForms.numbered_pinyin(reading["pinyin"]).presence }
    end

    def hokkien_forms(lexeme)
      @hokkien ||= {}
      @hokkien[lexeme.id] ||= Huayu::ReadingForms.hokkien_terms(lexeme.data["hokkien"]).to_set
    end

    def hokkien_hit?(lexeme, parsed)
      forms = hokkien_forms(lexeme)
      return false if forms.empty?
      return true if parsed.reading? && forms.intersect?(parsed.tokens.to_set)

      letters = Huayu::ReadingForms.latin_letters(parsed.lower)
      letters.present? && forms.include?(letters)
    end

    def tones_agree?(lexeme, parsed)
      spec = parsed.tones
      numbered_forms(lexeme).any? do |numbered|
        parts = numbered.scan(/([a-z]+)(\d)/)
        next false unless parts.length == spec.length

        parts.each_with_index.all? { |(_, tone), position| spec[position].nil? || spec[position] == tone.to_i }
      end
    end

    def meaning_hit?(lexeme, parsed)
      return false if parsed.lower.length < 2

      parsed.han? ? closeness(lexeme, parsed) == WHOLE_GLOSS : closeness(lexeme, parsed).present?
    end

    def closeness(lexeme, parsed)
      @closeness ||= {}
      @closeness.fetch([lexeme.id, parsed.lower]) do |key|
        @closeness[key] = closeness_of(glosses(lexeme), parsed.lower)
      end
    end

    def closeness_of(glosses, query)
      found = glosses.select { |gloss| gloss.include?(query) }
      return if found.empty?
      return WHOLE_GLOSS if found.any? { |gloss| terms(gloss).include?(query) }

      found.any? { |gloss| gloss.match?(/(?<![[:alnum:]])#{Regexp.escape(query)}(?![[:alnum:]])/) } ? WHOLE_WORD : PART
    end

    def glosses(lexeme)
      values = lexeme.meanings.values + (lexeme.page_side? ? lexeme.page_meanings.values : [])
      values.map { |meaning| Array(meaning).join(" ").downcase }
    end

    def terms(gloss) = gloss.gsub(ASIDE, "").split(GLOSS_BREAK).map { |term| term.strip.sub(ARTICLE, "") }
  end
end
