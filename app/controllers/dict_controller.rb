# frozen_string_literal: true

class DictController < ApplicationController
  allow_unauthenticated_access only: %i[index show]
  publicly_cacheable
  include Paginated
  include ProgressMarks
  include Filtered
  filtered_by :q

  PER_PAGE = 60
  KINDS = Lexeme::DICTIONARY_KINDS
  ENTRY_KINDS = [*KINDS, :pointer].freeze

  def index
    @levels = Huayu::TocflReadiness.new(user: current_user).levels
    @level = params[:level].presence_in(@levels.map { |stat| stat.collection.level_tag })
    @school = params[:school].presence_in(%w[1 2 3 4 5 6 7])
    @progress = params[:progress].presence_in(%w[new learning known])
    @sort = params[:sort].presence_in(%w[level freq]) || "level"
    @q = params[:q].to_s.strip

    scope = Lexeme.where(kind: KINDS).visible_to(current_user)
    scope = scope.where(id: level_lexeme_ids(@level)) if @level
    scope = scope.where("lexemes.data ->> 'tbcl_grade' = ?", @school) if @school
    if @q.present?
      scope = scope.matching(@q)
    end

    scope = filter_progress(scope, @progress) if @progress

    ordered = @sort == "freq" ? scope.frequency_order : scope.curriculum_order
    page, = paginate(ordered, per_page: PER_PAGE, content_key: content_key)
    @entries = page.to_a
    @places = @page == 1 ? Lexemes::PlaceSearch.new.call(Huayu::TypedQuery.normalize(@q)) : []
    load_progress(@entries)
  end

  def show
    @text = params[:text]
    @particle = Zhuci::Finder.call(@text)
    if @particle&.data&.dig("sole_sense") && @particle.text == @text
      return redirect_to(zhuci_entry_path(@particle.text))
    end

    entry = find_entry(@text)

    if entry.nil?
      variant = find_variant(@text)
      return redirect_to(dict_entry_path(variant.text)) if variant

      neighbor = Lexeme.visible_to(current_user).find_by(kind: %i[character radical], text: @text)
      neighbor ||= Lexeme.visible_to(current_user).find_by(id: @text) if @text.match?(/\A\d+\z/)
      return redirect_to(lexeme_page_path(neighbor)) if neighbor

      return show_place
    end

    return show_pointer(entry) if entry.pointer?

    @variants = Huayu::VariantForms.new(user: current_user).call(entry)
    @spelling = entry.text
    lexeme = @variants.first || entry
    twin = (@variants - [lexeme]).max_by { |row| row.senses.size }

    @profile = Huayu::WordProfile.new(lexeme, user: current_user, twin:)
    @sentence_profile = lexeme.sentence_profile
    @liangci = Liangci::Sidecar.new(user: current_user).call(@profile.content)
    @thesaurus = Lexemes::Thesaurus.new(user: current_user).call(@profile.content)
    @sketch = @profile.sketch
    @sketch_lexemes = resolve_collocates(@sketch)
    @revised = @profile.revised_senses(level: current_user&.level_grade)
    @named_places = Lexemes::PlaceSearch.new.named(lexeme.text)
    @areas = Place.areas.where(text: lexeme.text).to_a
    @taught_in = Huayu::CourseLessons.taught_word(
      course_spellings(lexeme),
      page: lexeme.kind,
      kinds: [lexeme.kind, ("measure_word" if @liangci.measure_word)].compact
    )
  end

  private

  def resolve_collocates(sketch)
    texts = sketch.relations.flat_map { |relation| relation.collocates.map(&:text) }.uniq
    return {} if texts.empty?

    Lexeme.visible_to(current_user).where(kind: %i[word collocation character], text: texts).index_by(&:text)
  end

  def course_spellings(lexeme)
    forms = Huayu::VariantForms.new(user: current_user).spellings(lexeme.text)
    [lexeme.text, @spelling, *@variants.map(&:text), *forms].uniq
  end

  def content_key
    return nil if @progress.present?

    ["dict", @level, @school, @q].join("|")
  end

  def find_entry(text)
    Lexeme.visible_to(current_user).where(kind: ENTRY_KINDS).index_by_spelling(text, preference: ENTRY_KINDS)[text]
  end

  def find_variant(text)
    spellings = Huayu::VariantForms.new(user: current_user).spellings(text) - [text]
    return nil if spellings.empty?

    Lexeme.visible_to(current_user).where(kind: KINDS, text: spellings).in_order_of(:text, spellings).first
  end

  def show_place
    @places = Lexemes::PlaceSearch.new.call(@text)
    name = @places.first&.text
    return render(:missing, status: :not_found) if name.nil? || name.length != @text.strip.length
    return redirect_to(dict_entry_path(name)) if name != @text

    @named, @places = @places.first.places, @places.drop(1)
    render(:place)
  end

  def show_pointer(entry)
    @entry = entry
    found = Lexeme.visible_to(current_user).where(kind: Huayu::TextAnalyzer::TOKEN_KINDS)
    @equivalents = found.index_by_spelling(entry.pointer_equivalents, preference: Huayu::TextAnalyzer::KIND_PREFERENCE)
    render(:pointer)
  end

  def level_lexeme_ids(level)
    collection = Collection.curated.find_by(kind: :tocfl, level_tag: level)
    collection ? collection.collection_items.select(:lexeme_id) : Lexeme.none
  end

  def filter_progress(scope, progress)
    owned = LexemeMemory.owned_by(current_user)
    case progress
    when "known"
      scope.where(id: owned.state_review.select(:lexeme_id))
    when "learning"
      scope.where(id: owned.active.where.not(state: %i[unseen review]).select(:lexeme_id))
    when "new"
      scope.where.not(id: owned.active.select(:lexeme_id))
    else
      scope
    end
  end
end
