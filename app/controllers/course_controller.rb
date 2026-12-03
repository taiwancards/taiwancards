# frozen_string_literal: true

class CourseController < ApplicationController
  include ProgressMarks

  allow_unauthenticated_access only: %i[index show exam countries]
  publicly_cacheable only: %i[index show exam countries]

  before_action :set_lesson, only: %i[show complete deck]
  before_action :set_stage, only: %i[exam complete_exam]

  def index
    @by_stage = Huayu::CourseLessons.by_stage
    @stages = Huayu::CourseLessons.stages.select { |stage| @by_stage[stage.slug].present? }
    @progress = learner_progress
    @completions = completions
    @resume = Huayu::CourseLessons.lessons.find { |lesson| @completions[lesson.slug].nil? } if @progress
    @starter = Learn::Starter.new(current_user)
    @stage_tab = starter_first? ? "starter" : (@resume&.stage || @stages.first&.slug)
  end

  def show
    text = Huayu::CourseText.new(locale: I18n.locale)
    @tokens = text.tokens(@lesson.lines)
    @labels = text.labels(@lesson.lines.map(&:who))
    @known_ids = started_lexeme_ids(@tokens.flatten.filter_map { |token| token.lexeme&.id }.uniq)
    @entries = vocabulary_entries
    @characters = Huayu::LessonCharacters.new(@lesson).call
    @grammar = @lesson.grammar.filter_map { |ref| [ref.lesson, @lesson.carrier(ref.slug)] if ref.lesson }
    @completion = completions[@lesson.slug]
    @slice = learner_progress&.slice_for(@lesson.stage)
    @previous, @next = Huayu::CourseLessons.neighbors(@lesson)
    @explainer = Huayu::CourseExplainer.new([@lesson])
    @starter_hint = starter_hint
  end

  def progress_report
    @progress = progress
    @pace = progress.pace
    @finish_by = finish_dates
    @finish_all = @pace&.finish_by(remaining_lessons)
    render("progress")
  end

  def exam
    @slice = learner_progress&.slice_for(@stage.slug)
    @completion = completions[exam_slug]
    @lessons = Huayu::CourseLessons.by_stage[@stage.slug].to_a
    @explainer = Huayu::CourseExplainer.new(@lessons)
  end

  def countries
    locale = Locales.known?(params[:lang]) ? params[:lang] : Locales::DEFAULT
    I18n.with_locale(locale) do
      rows = Huayu::CourseCountries.for(locale)
      words = Huayu::CourseText.new(locale:).words(rows.map { |row| row["zh"] })
      render(json: rows.map { |row| with_word(row, words[row["zh"]]) })
    end
  end

  def complete
    total = @lesson.exercises.size
    CourseCompletion.record(user: current_user, slug: @lesson.slug, score: params[:score].to_i.clamp(0, total), total:)
    redirect_to(course_lesson_path(@lesson), notice: t("course.saved"))
  end

  def complete_exam
    total = @stage.exam.size
    CourseCompletion.record(user: current_user, slug: exam_slug, score: params[:score].to_i.clamp(0, total), total:)
    redirect_to(course_exam_path(@stage), notice: t("course.saved"))
  end

  def deck
    desk = Collections::DeskBuilder.new(user: current_user).call(
      lexeme_ids: @lesson
        .vocabulary
        .select(&:for_deck?)
        .filter_map { |word| vocabulary_entries[word.lexeme_key]&.id }
        .uniq,
      name: deck_name
    )
    redirect_to(my_desk_path(desk), notice: t("desks.created"))
  end

  private

  def progress
    @progress_service ||= Huayu::CourseProgress.new(current_user)
  end

  def learner_progress = (progress if current_user)

  def completions = learner_progress&.completions || {}

  def starter_first? = @starter.underway? && Huayu::CourseLessons.lessons.none? { |lesson| @completions[lesson.slug] }

  def set_lesson
    @lesson = Huayu::CourseLessons.find(params[:slug])
    raise ActiveRecord::RecordNotFound if @lesson.nil?
  end

  def set_stage
    @stage = Huayu::CourseLessons.stage(params[:stage])
    raise ActiveRecord::RecordNotFound if @stage.nil? || @stage.exam.empty?
  end

  def exam_slug = @stage.exam_slug

  def with_word(row, token)
    return row if token.nil?

    row.merge(
      "token" => helpers.analyze_token_payload(token).merge(row.slice("zhuyin", "pinyin").compact.symbolize_keys)
    )
  end

  def starter_hint
    return nil unless @lesson == Huayu::CourseLessons.lessons.first && Huayu::StarterTrack.available?

    starter = Learn::Starter.new(current_user)
    return course_path(anchor: "starter") if starter.guest?

    starter_lesson_path(starter.next_lesson) if starter.underway?
  end

  def remaining_lessons
    Huayu::CourseLessons.lessons.count { |lesson| progress.completions[lesson.slug].nil? }
  end

  def finish_dates
    pace = progress.pace
    return {} if pace.nil?

    progress.slices.each_with_object({}) do |slice, dates|
      left = slice.lessons - slice.done
      next if left.zero?

      dates[slice.stage.slug] = pace.finish_by(lessons_before(slice) + left)
    end
  end

  def lessons_before(slice)
    progress
      .slices
      .take_while { |other| other.stage.slug != slice.stage.slug }
      .sum { |other| other.lessons - other.done }
  end

  def deck_name
    "#{t("course.deck_prefix", number: @lesson.number)} · #{@lesson.heading(I18n.locale)}"
  end

  def vocabulary_entries
    @vocabulary_entries ||= Huayu::CourseLessons.lexemes_for(
      @lesson.vocabulary.map { |word| [word.zh, word.pos] },
      scope: Lexeme.visible_to(current_user)
    )
  end
end
