# frozen_string_literal: true

module MandarinLineHelper
  MARKS = /([，。、；：？！]+)|([^，。、；：？！]+)/

  def mandarin_text(text) = text.blank? ? text : mandarin_line([text])

  def mandarin_line(parts)
    units = parts.flat_map { |part| part.is_a?(String) ? Huayu::LineBreaks.units(part) : [part] }
    safe_join(Huayu::LineBreaks.groups(units).map { |group| mandarin_group(group) })
  end

  def mandarin_word(text, content = text) = Huayu::LineBreaks::Unit.new(text:, kind: :core, content:)

  def mandarin_tokens(tokens)
    mandarin_line(tokens.flat_map { |token| mandarin_token_units(token) { yield(token) } })
  end

  def mandarin_token_units(token)
    return Huayu::LineBreaks.literals(token.text) if token.kind == :literal

    [mandarin_word(token.kind == :slot ? token.name : token.text, capture { yield(token) })]
  end

  def mandarin_cloze(pieces)
    mandarin_line(
      pieces.flat_map { |piece|
        next persona_units(piece.text, interactive: false) if piece.kind == :text
        next Huayu::LineBreaks.literals(piece.text) if piece.token&.kind == :literal

        [mandarin_word(piece.text, capture { yield(piece) })]
      }
    )
  end

  def mandarin_characters(text, contents)
    return safe_join(contents) unless Huayu::LineBreaks.sentence?(text)

    queue = contents.dup
    mandarin_line(
      Huayu::LineBreaks.units(text).map { |unit| unit.with(content: safe_join(queue.shift(unit.text.length))) }
    )
  end

  def mandarin_runs(runs, highlight)
    mandarin_line(
      runs.flat_map { |run|
        next Huayu::LineBreaks.literals(run.text) if run.lexeme.nil? && !run.text.match?(Huayu::TextAnalyzer::HAN)

        [mandarin_word(run.text, mandarin_run(run, accent: highlight.present? && run.text == highlight))]
      }
    )
  end

  private

  def mandarin_run(run, accent:)
    return tag.span(run.text, class: ("font-semibold text-primary" if accent)) if run.lexeme.nil?

    link_to(
      run.text,
      lexeme_page_path(run.lexeme),
      data: {no_swipe: ""},
      class: ["underline-offset-4 hover:underline", accent ? "font-semibold text-primary" : "hover:text-foreground"]
    )
  end

  def mandarin_group(group)
    return mandarin_kept(group.map { |part| mandarin_group(part) }) if group.first.is_a?(Array)
    return mandarin_space(group.first) if group.first.space?
    return mandarin_content(group.first) if group.one? && group.first.text.length == 1

    mandarin_kept(group.map { |unit| mandarin_content(unit) })
  end

  def mandarin_content(unit)
    return unit.content unless unit.kind == :closing

    safe_join(unit.text.scan(MARKS).map { |mark, other| mark ? tag.span(mark, class: "zh-mark") : other })
  end

  def mandarin_kept(contents) = tag.span(safe_join(contents), class: "zh-keep")

  def mandarin_space(unit) = tag.span(unit.content, style: "white-space: pre-wrap")
end
