# frozen_string_literal: true

module GradedHelper
  FINISH_FORM = "graded-finish"
  BOPOMOFO = /\p{Bopomofo}/
  HAN = /\p{Han}/

  def graded_finish_form = FINISH_FORM

  def graded_group_name(text)
    text.series ? t("graded.series.#{text.series}.title") : Graded::Levels.find(text.level).name
  end

  def graded_shelf_path(text)
    text.series ? graded_series_path(level: text.series) : graded_level_path(level: text.level)
  end

  def graded_tabs
    stories = Graded::Library.levels.sum { |level| Graded::Library.texts(level).size }
    [
      [t("graded.by_level"), stories, graded_path],
      *Graded::Library.series.map { |series|
        [t("graded.series.#{series}.title"), Graded::Library.texts(series).size, graded_series_path(level: series)]
      }
    ]
  end

  def graded_tab_active?(path) = current_page?(path) || (path == graded_path && action_name == "index")

  def graded_level_size(level)
    t(
      "graded.level_size",
      words: number_with_delimiter(level.words.round(-1)),
      chars: number_with_delimiter(level.chars.round(-1))
    )
  end

  def graded_title(text)
    return text.zh unless text.zhuyin?

    syllables = sentence_readings([text.zh])[text.zh]&.zhuyin.to_s.split(/[[:space:]]+/).grep(BOPOMOFO)
    return text.zh if syllables.empty?

    safe_join(syllables.map { |syllable| tag.span(reading_text(syllable), class: "whitespace-nowrap") }, " ")
  end

  def graded_zhuyin_words(tokens, syllables)
    queue = syllables.dup
    tokens.each_with_object([]) do |token, words|
      if token.kind == :literal
        mark = token.text.strip
        words.empty? ? words << [nil, "", mark] : words.last[2] += mark
      else
        words << [token, queue.shift(token.text.scan(HAN).size).join(" "), ""]
      end
    end
  end

  def aligned_syllables(reading, tokens)
    return nil if reading&.zhuyin.blank? || tokens.blank?

    syllables = reading.zhuyin.split(/[[:space:]]+/).grep(BOPOMOFO)
    words = tokens.reject { |token| token.kind == :literal }.sum { |token| token.text.scan(HAN).size }
    if syllables.size == words &&
        tokens.select { |token| token.kind == :literal }.none? { |token| token.text.match?(HAN) }
      syllables
    end
  end

  def graded_read_label(completion)
    return t("graded.read") unless completion.quizzed?

    t("graded.read_with_score", score: completion.score, total: completion.total)
  end
end
