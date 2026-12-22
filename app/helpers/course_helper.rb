# frozen_string_literal: true

module CourseHelper
  REGISTER_STYLES = {
    "spoken" => "border-sky-500 text-sky-600",
    "written" => "border-violet-500 text-violet-600"
  }.freeze

  PERSONA_SLOT_CLASSES = "persona-slot rounded-sm data-[persona-state=empty]:underline " \
    "data-[persona-state=empty]:decoration-dashed data-[persona-state=empty]:underline-offset-4 " \
    "data-[persona-state=empty]:text-muted-foreground"
  PERSONA_ACTIVE_CLASSES = "data-[persona-state=empty]:cursor-pointer data-[persona-state=empty]:hover:text-primary"

  def course_register_chip(word)
    return nil unless word.marked?

    tag.span(
      t("course.registers.#{word.register}"),
      class: class_names("shrink-0 rounded-full border px-2 py-0.5 text-xs", REGISTER_STYLES[word.register])
    )
  end

  def course_word_path(word, entries)
    entry = entries[word.lexeme_key]
    entry && lexeme_page_path(entry)
  end

  def course_lesson_number(lesson)
    t("course.lesson_number", number: lesson.number)
  end

  def course_tab_titles(lesson)
    lesson.tabs(culture: course_culture?(lesson)).map { |tab| [tab, course_tab_title(lesson, tab)] }
  end

  def course_culture?(lesson)
    lesson.usage.any? || lesson.culture_note&.present_in?(I18n.locale) || course_links(lesson).any?
  end

  def course_tab_title(lesson, tab)
    case tab
    when "text"
      lesson.dialogue? ? t("course.dialogue") : t("course.passage")
    when "words"
      t("course.vocabulary")
    else
      t("course.#{tab}")
    end
  end

  def course_grammar_chips(lesson)
    refs = lesson.taught_grammar
    repeated = refs.map { |ref| ref.lesson.head }.tally.select { |_head, count| count > 1 }.keys
    plain = refs.to_h { |ref| [ref, ref.lesson.pattern.to_s.sub(/\d+\z/, "").presence || ref.lesson.head] }
    clashing = plain.values.tally.select { |_label, count| count > 1 }.keys
    refs.map do |ref|
      point = ref.lesson
      label = if repeated.exclude?(point.head)
        point.head
      elsif clashing.include?(plain[ref])
        point.pattern.presence || point.head
      else
        plain[ref]
      end

      [label, ref, point]
    end
  end

  def course_resume_path(resume) = course_lesson_path(resume.lesson, anchor: (resume.tab if resume.current?))

  def course_resume_label(resume, otherwise) = resume.current? ? t("course.continue") : otherwise

  def course_resume_left(resume)
    t("course.tasks_left", count: resume.left) if resume.current? && resume.left.positive?
  end

  def persona_text(text, lang, interactive: true)
    return nil if text.blank?

    return mandarin_line(persona_units(text, interactive:)) if lang == Huayu::CoursePersona::MANDARIN

    safe_join(
      Huayu::CoursePersona.pieces(text).map { |piece|
        piece.is_a?(String) ? course_unbroken_blanks(piece) : persona_slot(piece, lang, interactive:)
      }
    )
  end

  def persona_units(text, interactive: true)
    lang = Huayu::CoursePersona::MANDARIN
    Huayu::CoursePersona.pieces(text).flat_map do |piece|
      if piece.is_a?(String)
        Huayu::LineBreaks.units(piece).map { |unit| unit.with(content: course_unbroken_blanks(unit.text)) }
      else
        [mandarin_word(Huayu::CoursePersona.fallback(piece, lang), persona_slot(piece, lang, interactive:))]
      end
    end
  end

  def course_unbroken_blanks(text)
    blank = Huayu::CourseTasks::BLANK
    return text unless text.include?(blank)

    safe_join(
      text.split(/(#{Regexp.escape(blank)})/).map { |chunk|
        chunk == blank ? tag.span(chunk, class: "whitespace-nowrap") : chunk
      }
    )
  end

  def persona_slot(slot, lang, interactive: true, ruby: false, layer: nil)
    fallback = Huayu::CoursePersona.fallback(slot, lang)
    tag.span(
      persona_fallback_content(slot, lang, fallback, ruby:, layer:),
      class: class_names(PERSONA_SLOT_CLASSES, PERSONA_ACTIVE_CLASSES => interactive),
      role: ("button" if interactive),
      tabindex: (0 if interactive),
      data: {
        persona_target: "slot",
        persona_state: "empty",
        persona_slot: slot.name,
        persona_form: slot.form,
        persona_lang: lang,
        persona_opening: (true if slot.opening),
        persona_ruby: (true if ruby),
        persona_layer: layer,
        action: ("click->persona#edit keydown.enter->persona#edit" if interactive)
      }
    )
  end

  def persona_fallback_content(slot, lang, fallback, ruby:, layer:)
    return fallback unless lang == Huayu::CoursePersona::MANDARIN

    reading = Huayu::CoursePersona.fallback_reading(slot)
    return fallback if reading.nil?
    return reading_text(reading[layer.to_s].to_s) if layer

    ruby ? zhuyin_ruby(fallback, reading["zhuyin"], context: :text) : fallback
  end

  def course_speaker(who, token = nil)
    speaker = Huayu::CourseLessons.speaker(who)
    return who if speaker.nil?
    return persona_slot(learner_slot, Huayu::CoursePersona::MANDARIN, ruby: true) if speaker.learner?

    course_cast_label(who, token)
  end

  def course_speaker_pinyin(who)
    speaker = Huayu::CourseLessons.speaker(who)
    return nil if speaker.nil?
    if speaker.learner?
      return persona_slot(learner_slot, Huayu::CoursePersona::MANDARIN, interactive: false, layer: "pinyin")
    end

    reading_text(Huayu::CourseCast.find(who)&.said&.last)
  end

  def course_cast_label(zh, token = nil)
    zhuyin, pinyin = Huayu::CourseCast.find(zh)&.said
    label = zhuyin ? zhuyin_ruby(zh, zhuyin, context: :text) : tag.span(zh, lang: "zh-TW")
    return label if token&.lexeme.nil?

    payload = analyze_token_payload(token).merge({zhuyin:, pinyin:}.compact)
    tag.span(
      label,
      class: "cursor-pointer rounded transition-colors hover:bg-primary/10",
      data: {
        analyzer_target: "word",
        token: payload.to_json,
        lexeme_id: token.lexeme.id,
        action: "click->analyzer#open"
      }
    )
  end

  def course_newcomers(lesson, labels)
    Huayu::CourseCast.newcomers(lesson).filter_map do |who|
      member = Huayu::CourseCast.find(who)
      [member, labels[who], Huayu::CourseLessons.speaker(who)] if member
    end
  end

  def course_rows(lesson, tokens, labels = {}) = lesson.parts.map { |part| course_row(part, tokens, labels) }

  def course_row(part, tokens, labels = {}, speaker: true)
    named = speaker && part.who.present?
    [
      part.zh,
      tokens[part.zh] || [],
      persona_text(part.translation(I18n.locale), part.translated_in(I18n.locale)),
      (course_speaker(part.who, labels[part.who]) if named),
      part.grammar.filter_map { |slug| Huayu::GrammarLessons.find(slug) },
      (course_speaker_pinyin(part.who) if named)
    ]
  end

  def course_value_pinyin(part)
    return nil unless show_pinyin?

    safe_join(part.texts.map { |text| persona_reading(text, :pinyin) }.compact_blank, " ")
  end

  def course_side(part)
    side = part.detail("side")
    return side if %w[me other].include?(side)

    Huayu::CourseLessons.speaker(part.who)&.learner? ? "me" : "other"
  end

  def course_row_marks(part)
    options = Array(part.detail("options"))
    ticked = part.detail("ticked")
    price = (tag.span(part.detail("price"), class: "course-price") if part.detail("price").present?)
    return [course_box(ticked), price] if options.empty?

    chosen = Array(ticked).map(&:to_s)
    boxes = options.map do |option|
      tag.span(safe_join([course_box(chosen.include?(option.to_s)), option]), class: "course-option", lang: "zh-TW")
    end

    [nil, safe_join([tag.span(safe_join(boxes), class: "course-options"), price].compact)]
  end

  def course_box(ticked)
    return nil if ticked.nil?

    return tag.span(ticked.to_s, class: "course-box is-ticked") if ticked.is_a?(Integer)

    safe_join(
      [
        tag.span(("✓" if ticked), class: class_names("course-box", "is-ticked" => ticked), "aria-hidden": true),
        (tag.span(t("course.ticked"), class: "sr-only") if ticked)
      ].compact
    )
  end

  def course_link(link)
    case link.type
    when "culture"
      note = Huayu::CourseLessons.culture_note(link.ref)
      [t("nav.culture"), note.title(I18n.locale), culture_path(anchor: note.slug)] if note&.present_in?(I18n.locale)
    when "everyday"
      area, tag = link.ref.to_s.split("/", 2)
      label = tag ? everyday_tag_label(tag) : t("everyday.scenarios.#{area}")
      [t("nav.everyday"), label, everyday_path(area:, tag:)]
    when "phrases"
      scene = Huayu::TaiwanPhrases.scene(link.ref)
      [t("nav.phrases"), scene.name(I18n.locale), phrases_path(scene: scene.id)] if scene
    when "notices"
      course_notice_link(link.ref)
    when "metro", "calendar", "medicine"
      [t("nav.#{link.type}"), nil, public_send(:"#{link.type}_path")]
    end
  end

  def course_notice_link(ref)
    notice = Huayu::TaiwanNotices.find(ref)
    if notice
      [
        t("nav.notices"),
        notice.name(I18n.locale),
        notices_situation_path(situation: notice.situation, anchor: notice.id)
      ]
    elsif Huayu::TaiwanNotices.situations.include?(ref)
      [t("nav.notices"), t("notices.situations.#{ref}.name"), notices_situation_path(situation: ref)]
    end
  end

  def course_links(lesson)
    shown = lesson.culture_note&.slug
    lesson
      .links
      .reject { |link| link.type == "culture" && link.ref == shown }
      .filter_map { |link| course_link(link) }
  end

  def course_task_block(exercise)
    return nil unless exercise.kind == "cloze" && (target = exercise.target)

    block = Huayu::CourseLessons.find(target.lesson)&.blocks&.[](target.block)
    return nil if block.nil? || block.dialogue? || block.parts[target.line].nil?

    parts = block.parts.dup
    parts[target.line] = parts[target.line].gapped(exercise.right_option.to_s)
    block.with(parts:)
  end

  def persona_readings(texts)
    sentence_readings(Array(texts).flat_map { |text| course_pieces(text).grep(String) }.compact_blank)
  end

  def persona_reading(text, layer)
    pieces = course_pieces(text)
    return reading_text(sentence_readings([text])[text]&.public_send(layer)) if pieces == [text]

    parts = pieces.map do |piece|
      case piece
      when String
        reading_text(sentence_readings([piece])[piece]&.public_send(layer))
      when Huayu::CourseCast::Name
        piece.reading(layer)
      else
        persona_slot(piece, Huayu::CoursePersona::MANDARIN, interactive: false, layer:)
      end
    end

    safe_join(parts.compact_blank, " ")
  end

  def course_pieces(text)
    Huayu::CoursePersona.pieces(text).flat_map { |piece|
      piece.is_a?(String) ? Huayu::CourseCast.pieces(piece) : [piece]
    }
  end

  def course_name(name)
    tag.span(zhuyin_ruby(name.text, name.said.first, context: :text), class: "mx-0.5", data: {cast: name.who})
  end

  def persona_reading_lines(text)
    persona_readings([text])
    zhuyin = persona_reading(text, :zhuyin)
    pinyin = persona_reading(text, :pinyin)
    safe_join(
      [
        (tag.div(zhuyin, class: "zy-line", lang: "zh-TW") if zhuyin.present?),
        (tag.div(pinyin, class: "py-line", lang: "zh-Latn") if pinyin.present?)
      ].compact
    )
  end

  def persona_attributes
    {
      "controller" => "persona",
      "persona-countries-url-value" => course_countries_path(lang: I18n.locale, locale: nil),
      "persona-readings-url-value" => Huayu::NameReadings.url,
      "persona-ruby-class-value" => "zy-#{zhuyin_position_for(:text) == "over" ? "over" : "right"}",
      "persona-locale-value" => Locales.key(I18n.locale),
      "persona-open-label-value" => t("course.persona.open"),
      "persona-edit-label-value" => t("course.persona.edit")
    }.compact
  end

  def learner_slot = Huayu::CoursePersona::Slot.new(name: "name", form: nil, opening: false)
end
