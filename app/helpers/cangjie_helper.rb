# frozen_string_literal: true

module CangjieHelper
  GROUP_TINTS = {
    "nature" => "bg-brand/10 text-brand",
    "strokes" => "bg-amber-500/10 text-amber-700",
    "body" => "bg-rose-500/10 text-rose-700",
    "shapes" => "bg-emerald-500/10 text-emerald-700",
    "special" => "bg-muted text-muted-foreground"
  }.freeze

  LEVEL_TINTS = {
    "Novice1" => "bg-emerald-500/15 text-emerald-700",
    "Novice2" => "bg-emerald-500/10 text-emerald-700",
    "A1" => "bg-sky-500/15 text-sky-700",
    "A2" => "bg-sky-500/10 text-sky-700",
    "B1" => "bg-amber-500/15 text-amber-700",
    "B2" => "bg-amber-500/10 text-amber-700",
    "C" => "bg-muted text-muted-foreground"
  }.freeze

  LEVEL_ORDER = %w[Novice1 Novice2 A1 A2 B1 B2 C].freeze
  LADDER_BAND = 50
  LINE_FIELDS = %w[codes mates].freeze

  def cangjie_text(row) = Huayu::CangjieLessons.text(row, I18n.locale)
  def cangjie_html(row) = mark_script(cangjie_text(row))
  def cangjie_group_for(key) = Huayu::CangjieLessons.group_for(key)
  def cangjie_group_tint(id) = GROUP_TINTS.fetch(id, GROUP_TINTS["special"])
  def cangjie_level_tint(level) = LEVEL_TINTS.fetch(level, "bg-muted text-muted-foreground")
  def cangjie_level_label(level) = level.to_s.sub("Novice", "N")
  def cangjie_stage_label(stage) = Huayu::CangjieLessons.stage_name(stage, I18n.locale)
  def cangjie_lesson_badge(lesson) = lesson.letter || lesson.id.to_s

  def cangjie_page_data(chars)
    {
      chars: chars,
      confusables: Huayu::CangjieLessons.confusables.map { |row| {keys: row["keys"], text: cangjie_html(row["text"])} },
      rules: Huayu::CangjieLessons.rules.transform_values { |row| cangjie_html(row) },
      labels: t("cangjie_lessons.tasks"),
      keys: Huayu::Cangjie::KEYS
    }
  end

  def cangjie_lesson_chars(lesson)
    Huayu::CangjieLessons.characters_in(lesson).index_with do |char|
      cangjie_entry(char, lesson)
    end
  end

  def cangjie_speed_chars
    (Huayu::CangjieLessons.core + Huayu::CangjieLessons.exam).to_h { |row| [row["char"], {codes: row["codes"]}] }
  end

  def cangjie_entry(char, lesson)
    row = Huayu::CangjieLessons.chars.fetch(char)
    entry = row.slice(*LINE_FIELDS, "dropped")
    entry["rule"] = row["rule"] if row["rule"] && lesson.names?(row["rule"])
    entry["strokes"] = row["strokes"].to_a.map { |path| cangjie_outline(path) } unless lesson.ladder?
    entry["parts"] = row["parts"].to_a.map do |part|
      part.except(*("role" unless lesson.cuts?)).merge("name" => cangjie_html(part["name"]))
    end
    entry["not"] = row["not"].merge("text" => cangjie_html(row["not"]["text"])) if row["not"]
    %w[cut why note].each { |field| entry[field] = cangjie_html(row[field]) if row[field] }
    entry["japan"] = cangjie_japan(row)
    entry.compact_blank
  end

  def cangjie_japan(row)
    return unless Locales.kanji_bridge? && row["japan"]

    row["japan"].slice("jp").merge("note" => mark_script(row["japan"]["note"]))
  end

  def cangjie_japan_notes(tasks)
    chars = tasks.reject { |task| task["kind"] == "line" }.filter_map { |task| task["char"] }.uniq
    chars.index_with { |char| cangjie_japan(Huayu::CangjieLessons.chars.fetch(char, {})) }.compact
  end

  def cangjie_outline(path) = path.gsub(/\s*([A-Za-z])\s*/, "\\1")

  def cangjie_tasks(tasks) = tasks.map { |task| cangjie_task(task) }

  def cangjie_task(task)
    case task["kind"]
    when "line"
      task
        .slice("kind")
        .merge("items" => task["items"].map { |item| item.merge("gloss" => cangjie_html(item["gloss"])) })
    when "choose", "key"
      task.except("why", "question").merge(
        {
          "ask" => task["ask"] || "key",
          "question" => (cangjie_html(task["question"]) if task["question"]),
          "why" => (cangjie_html(task["why"]) if task["why"]),
          "options" => task["options"].map { |option|
            option["why"] ? option.merge("why" => cangjie_html(option["why"])) : option
          }
        }.compact
      )
    else
      task
    end
  end

  def cangjie_steps(tasks)
    cangjie_tasks(tasks).flat_map do |task|
      task["kind"] == "line" ? task["items"].map { |item| {"kind" => "line"}.merge(item) } : [task]
    end
  end

  def cangjie_question(task)
    return if task.blank?

    kind = task["options"] ? "ask_#{task["ask"]}" : "#{task["kind"]}_question"
    task["question"] || t("cangjie_lessons.tasks.#{kind}")
  end

  def cangjie_tally(tasks, mode)
    return if tasks.size < 2

    "1 / #{tasks.size}#{" · ✓ 0" if mode == "quiz"}"
  end

  def cangjie_shape(from, strokes, css: "size-16")
    paths = Huayu::CangjieLessons.chars.dig(from, "strokes").to_a
    return tag.span(from, lang: "zh-TW", class: "text-5xl") if paths.empty?

    shapes = paths.each_with_index.map do |path, index|
      tag.path(d: cangjie_outline(path), class: strokes.include?(index + 1) ? "cj-part cj-tone-1" : "cj-rest-faint")
    end

    tag.svg(viewBox: "0 0 1024 1024", class: "cj-glyph #{css}", "aria-hidden": true) do
      tag.g(safe_join(shapes), transform: "scale(1,-1) translate(0,-900)")
    end
  end
end
