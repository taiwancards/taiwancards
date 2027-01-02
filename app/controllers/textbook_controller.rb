# frozen_string_literal: true

class TextbookController < ApplicationController
  include ProgressMarks

  before_action :require_restricted_access

  def index
    @books = TextbookLesson.books
  end

  def show
    @textbook_lesson = find_lesson
    @neighbors = neighbors(@textbook_lesson)
    @collection = Collection
      .curated
      .lesson
      .where("name LIKE ?", "#{Collection.sanitize_sql_like("Textbook #{@textbook_lesson.label} ·")}%")
      .first
    structured if @textbook_lesson.content.present?
  end

  def mark_known
    textbook_lesson = find_lesson
    texts = textbook_lesson.words.flat_map do |entry|
      Textbook::Spellings.of(entry["traditional"].presence || entry["word"])
    end

    lexemes = Lexeme
      .where(kind: %i[character word])
      .where(text: texts.uniq)
      .to_a

    marker = Lexemes::KnownMarker.new(current_user)
    meaning = params[:only] == "meaning"
    result = meaning ? marker.know_meaning(lexemes) : marker.call(lexemes)

    redirect_to(
      textbook_lesson_path(book: params[:book], lesson: params[:lesson]),
      notice: t(meaning ? "textbook.marked_meaning" : "textbook.marked_known", count: result[:lexemes])
    )
  end

  def deck
    textbook_lesson = find_lesson
    desk = Collections::DeskBuilder.new(user: current_user).call(
      lexeme_ids: Textbook::Vocabulary.new(textbook_lesson).lexeme_ids,
      name: "#{t("textbook.lesson_page.deck_prefix", label: textbook_lesson.label)} · #{textbook_lesson.title_for(:ru)}"
    )
    redirect_to(my_desk_path(desk), notice: t("desks.created"))
  end

  private

  def find_lesson = TextbookLesson.find_by!(book: params[:book], lesson: params[:lesson])

  def structured
    @content = Textbook::LessonContent.new(@textbook_lesson.content)
    @vocabulary = Textbook::Vocabulary.new(@textbook_lesson, content: @content)
    @characters = Textbook::NewCharacters.new(@textbook_lesson, vocabulary: @vocabulary)
    @tokens = Huayu::TextAnalyzer.new(locale: I18n.locale).analyze_map(@content.mandarin)
    own = @vocabulary.items.filter_map(&:token) + @characters.tokens
    @known_ids = known_lexeme_ids((@tokens.values.flatten + own).filter_map { |token| token.lexeme&.id }.uniq)
    render("lesson")
  end

  def neighbors(current)
    ordered = TextbookLesson.ordered.pluck(:book, :lesson)
    index = ordered.index([current.book, current.lesson])
    {
      previous: index&.positive? ? ordered[index - 1] : nil,
      next: index && ordered[index + 1]
    }
  end
end
