# frozen_string_literal: true

class ZhuciController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable
  FAMILIES = %w[core taiwan tails cluster].freeze
  PLACES = {"first" => -1, "last" => 1}.freeze

  def index
    all = ordered
    @groups = FAMILIES.index_with { |family| all.select { |entry| entry.data["family"] == family } }.compact_blank
    @total = all.size
    @guide = Zhuci::Guide.new(all)
  end

  def show
    @entry = Lexeme.find_by(kind: :particle, text: params[:text])
    return redirect_to(zhuci_entry_path(@entry.text)) if @entry.nil? && (@entry = Zhuci::Finder.call(params[:text]))
    if @entry.nil? && (pointer = Zhuci::Guide.pointer_for(params[:text]))
      return redirect_to(zhuci_path(anchor: pointer.anchor))
    end

    return render(:missing, status: :not_found) if @entry.nil?

    @character = Lexeme.visible_to(current_user).find_by(kind: %i[character radical], text: @entry.text)
    @word = word_beyond_particle(@entry)
    @lesson = Huayu::GrammarLessons.find(@entry.data["grammar"]) if @entry.data["grammar"].present?
    @senses = Array(@entry.data["senses"])
    @examples = displayed_examples(@entry)
    @lines = Zhuci::ExampleReadings.new(@entry, ordered).call(@examples.map { |row| row["zh"] })
    @sense_lessons = sense_lessons(@senses)
    @neighbors = neighbors_of(@entry)
    if @entry.data["sole_sense"]
      @taught_in = Huayu::CourseLessons.taught_word([@entry.text], page: "word", kinds: %w[word])
    end
  end

  private

  def ordered
    @ordered ||= Lexeme.where(kind: :particle).order(Arel.sql("(lexemes.data ->> 'rank')::int NULLS LAST")).to_a
  end

  def displayed_examples(entry)
    Array(entry.data["examples"])
      .select { |row| row.is_a?(Hash) && row["zh"].present? }
      .each_with_index
      .sort_by { |row, index| [PLACES.fetch(row["place"], 0), index] }
      .map(&:first)
  end

  def word_beyond_particle(entry)
    return nil if entry.data["sole_sense"]

    Lexeme.visible_to(current_user).where(kind: Lexeme::DICTIONARY_KINDS, text: entry.text).order(:kind).first
  end

  def sense_lessons(senses)
    senses
      .flat_map { |sense| Array(sense["lessons"]) }
      .uniq
      .filter_map { |slug| Huayu::GrammarLessons.find(slug) }
      .index_by(&:slug)
  end

  def neighbors_of(entry)
    all = ordered
    index = all.index(entry)
    return [nil, nil] if index.nil?

    [(all[index - 1] if index.positive?), all[index + 1]]
  end
end
