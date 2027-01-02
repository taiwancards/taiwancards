# frozen_string_literal: true

module WenyanHelper
  OPENING = /\A[「『（《]\z/
  Reading = Data.define(:zhuyin, :pinyin)
  SCRIPTS = {"bamboo" => %w[clerical seal regular], "paper" => %w[regular clerical seal], "print" => %w[regular]}.freeze

  def wenyan_old_readings(lesson, line)
    readings = wenyan_readings(lesson, line)
    line.bridges.map { |bridge|
      bridge.old.map { |token| readings.shift(token.text.length).join(" ") if token.id }
    }
  end

  def wenyan_new_readings(lesson)
    @wenyan_new_readings ||= begin
      sentences = lesson.lines.flat_map(&:bridges).map { |bridge| wenyan_joined(bridge) }
      sentence_readings(sentences)
    end
  end

  def wenyan_new_reading(lesson, bridge)
    sentence = wenyan_joined(bridge)
    said = wenyan_new_readings(lesson)[sentence]
    zhuyin = said&.zhuyin.to_s.split
    return [] unless zhuyin.size == sentence.scan(/\p{Han}/).size

    pinyin = Array(Huayu::Zhuyin.syllabify(Huayu::SpokenTones.plain(said.pinyin.to_s))).pluck("pinyin")
    pinyin = [] unless pinyin.size == zhuyin.size

    bridge.new.map { |token|
      size = token.text.scan(/\p{Han}/).size
      Reading.new(zhuyin: zhuyin.shift(size).join(" "), pinyin: pinyin.shift(size).join(" "))
    }
  end

  def wenyan_columns(lesson) = lesson.characters.join

  def wenyan_scripts(lesson)
    SCRIPTS.fetch(lesson.material, []).filter_map { |script|
      font = whole_font(script)
      [script, font] if font || script == "regular"
    }
  end

  def wenyan_sheet_note(lesson, script)
    lacking = lesson.lacking(script)
    composed = script == "seal" && Huayu::Calligraphy.seal_label(lesson.characters) != "seal_attested"
    notes = [
      t("wenyan.sheet.scripts.#{script}"),
      (t("wenyan.sheet.composed") if composed),
      (t("wenyan.sheet.lacking", characters: lacking.join("、")) if lacking.any?)
    ]
    mark_script(notes.compact.join(" "))
  end

  def wenyan_pinyin(lesson, line)
    words = line.words.map { |piece| lesson.words[piece.id] }
    said_text(words.map(&:text).join, pinyin: words.map(&:pinyin).join(" "))
  end

  def wenyan_example_reading(example)
    zhuyin, pinyin = Huayu::SpokenTones.pair(example.zh, example.zhuyin, example.pinyin)
    safe_join(
      [
        tag.div(reading_text(zhuyin), class: "zy-line", lang: "zh-TW"),
        tag.div(reading_text(pinyin), class: "py-line", lang: "zh-Latn")
      ]
    )
  end

  def wenyan_roles
    Huayu::WenyanLessons::ROLES.index_with { |role| HanScript.plain(t("wenyan.roles.#{role}")) }
  end

  def wenyan_pauses(lesson)
    marks = lesson.pause_lines.flat_map(&:pieces).each_with_object([]) do |piece, marks|
      next if piece.text.match?(OPENING)

      if piece.mark?
        marks[-1] = [marks.last.first, true]
      else
        piece.text.each_char { |char| marks << [char, false] }
      end
    end
    marks[...-1] << [marks.last.first, false]
  end

  def wenyan_modern(text, entries)
    entry = entries[text]
    return tag.span(text, lang: "zh-TW", class: "font-medium") if entry.nil?

    link = link_to(
      text,
      entry.character? ? character_path(text:) : dict_entry_path(text:),
      lang: "zh-TW",
      class: "inline-flex min-h-11 items-center font-medium text-primary underline-offset-4 hover:underline mouse:min-h-0"
    )
    safe_join([link, tag.span(entry.gloss, class: "text-muted-foreground")], " ")
  end

  def wenyan_school_lesson(text) = Huayu::WenyanLessons.titled(text["zh"])

  private

  def wenyan_joined(bridge) = bridge.new.map(&:text).join

  def wenyan_readings(lesson, line)
    words = line.words.map { |piece| lesson.words[piece.id] }
    said, = Huayu::SpokenTones.pair(words.map(&:text).join, words.map(&:zhuyin).join(" "), nil)
    said.split
  end
end
