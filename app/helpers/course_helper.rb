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

  def persona_text(text, lang, interactive: true)
    return nil if text.blank?

    pieces = Huayu::CoursePersona.pieces(text)
    safe_join(pieces.map { |piece| piece.is_a?(String) ? piece : persona_slot(piece, lang, interactive:) })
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
    return reading[layer.to_s].to_s if layer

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

    Huayu::CourseCast.find(who)&.pinyin
  end

  def course_cast_label(zh, token = nil)
    member = Huayu::CourseCast.find(zh)
    label = member&.zhuyin ? zhuyin_ruby(zh, member.zhuyin, context: :text) : tag.span(zh, lang: "zh-TW")
    return label if token&.lexeme.nil?

    payload = analyze_token_payload(token).merge({zhuyin: member&.zhuyin, pinyin: member&.pinyin}.compact)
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

  def course_lines(lesson, tokens, labels = {})
    lesson.lines.each_with_index.map do |line, index|
      grammar = line.grammar.filter_map { |slug| Huayu::GrammarLessons.find(slug) }
      translation = persona_text(line.translation(I18n.locale), line.translated_in(I18n.locale))
      speaker = (course_speaker(line.who, labels[line.who]) if line.who.present?)
      [
        line.zh,
        tokens[index] || [],
        translation,
        speaker,
        grammar,
        (course_speaker_pinyin(line.who) if line.who.present?)
      ]
    end
  end

  def persona_readings(texts)
    sentence_readings(Array(texts).flat_map { |text| course_pieces(text).grep(String) }.compact_blank)
  end

  def persona_reading(text, layer)
    pieces = course_pieces(text)
    return sentence_readings([text])[text]&.public_send(layer) if pieces == [text]

    parts = pieces.map do |piece|
      case piece
      when String
        sentence_readings([piece])[piece]&.public_send(layer)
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
    tag.span(zhuyin_ruby(name.text, name.zhuyin, context: :text), class: "mx-0.5", data: {cast: name.who})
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
