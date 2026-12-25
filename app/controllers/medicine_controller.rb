# frozen_string_literal: true

class MedicineController < ApplicationController
  include DeferredParts
  include SharedMarkup

  allow_unauthenticated_access
  publicly_cacheable
  deferred_parts :part
  helper_method :words_of
  CATEGORIES = Huayu::MedicineImporter::CATEGORIES
  STATION = /data-station="([^"]+)"/

  before_action :load_contents

  def show
    @section = params[:section]
    raise ActiveRecord::RecordNotFound if @section && !@sections.key?(@section)
    return if @lexeme_ids.empty?

    @diagrams = shared_partial("medicine/diagrams", visibility) { load_words && {} }
    @cards = ContentCache.fetch("medicine/cards", I18n.locale, visibility) {
      cards_for(@diagrams.scan(STATION).flatten)
    }
  end

  def part
    category = params[:section]
    raise ActiveRecord::RecordNotFound unless @sections.key?(category)

    render_part("med-#{category}-words", words_of(category))
  end

  private

  def visibility = Lexeme.visibility_key(current_user)

  def load_contents
    @collection = Collection.curated.find_by(kind: :medicine)
    @lexeme_ids, @sections = ContentCache.fetch("medicine/contents", visibility) do
      rows = words.pluck(Arel.sql("lexemes.id"), Arel.sql("lexemes.data -> 'med' ->> 'category'"))
      [rows.map(&:first), rows.map(&:last).tally.slice(*CATEGORIES)]
    end
  end

  def words
    return Lexeme.none if @collection.nil?

    @collection.lexemes.visible_to(current_user).order(Arel.sql("collection_items.position"))
  end

  def load_words = @by_text ||= words.index_by(&:text)

  def words_of(category)
    shared_partial("medicine/words", category, visibility, shared: current_user.nil?) do
      lexemes = words.where("lexemes.data -> 'med' ->> 'category' = ?", category).to_a
      @by_text = words.where(text: lexemes.filter_map { |lexeme| pair_text(lexeme) }).index_by(&:text)
      {lexemes:}
    end
  end

  def pair_text(lexeme) = lexeme.data["med"].to_h.values_at("folk", "formal").compact.first

  def cards_for(texts)
    load_words
    texts.uniq.filter_map { |text| @by_text[text] }.to_h { |lexeme| [lexeme.text, card_for(lexeme).stringify_keys] }
  end

  def card_for(lexeme)
    med = lexeme.data["med"] || {}
    pair = @by_text[pair_text(lexeme)]
    {
      text: lexeme.text,
      zhuyin: lexeme.page_readings["zhuyin"],
      pinyin: lexeme.spelled_pinyin(lexeme.page_readings),
      meaning: helpers.shown_gloss(lexeme.page_meaning, lexeme),
      note: lexeme.page_note,
      pairLabel: (t("medicine.#{med["folk"] ? "folk_label" : "formal_label"}") if pair_text(lexeme)),
      pairText: pair_text(lexeme),
      pairReading: pair && (pair.page_readings["zhuyin"] || pair.spelled_pinyin(pair.page_readings)),
      href: dict_entry_path(lexeme.text)
    }.compact
  end
end
