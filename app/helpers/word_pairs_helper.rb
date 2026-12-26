# frozen_string_literal: true

module WordPairsHelper
  COLUMNS = {2 => "sm:grid-cols-2", 3 => "sm:grid-cols-3"}.freeze
  WIDE_COLUMNS = {2 => "md:grid-cols-2", 3 => "md:grid-cols-3"}.freeze
  CONTRAST_CLASSES = {form: "text-brand [--zy-color:var(--brand)]", tone: "[--zy-color:var(--brand)]"}.freeze
  PINYIN_CONTRAST = "text-brand"

  def pair_columns(count, wide: false) = (wide ? WIDE_COLUMNS : COLUMNS)[count.clamp(2, 3)]

  def everyday_pairs(area, tag)
    return [] if area.blank?
    return Huayu::WordPairs.for_link("everyday", "#{area}/#{tag}") if tag.present?

    Huayu::WordPairs.lessons.select do |pair|
      pair.links.any? { |link| link.type == "everyday" && link.ref.start_with?("#{area}/") }
    end
  end

  def pair_word_ruby(word, marks)
    zhuyin_ruby(word.zh, word.zhuyin, context: :entry, marks: marks&.map { |mark| CONTRAST_CLASSES[mark] })
  end

  def pair_word_pinyin(word, marks)
    parts = pinyin_parts(word.pinyin.to_s)
    return reading_text(word.pinyin) if marks.nil? || marks.none? || parts&.size != marks.size

    safe_join(
      parts.zip(marks).map { |part, mark|
        mark ? tag.span(reading_text(part), class: PINYIN_CONTRAST) : reading_text(part)
      }
    )
  end

  private

  def pinyin_parts(pinyin)
    syllables = Huayu::Zhuyin.syllabify(Huayu::SpokenTones.plain(pinyin))
    return if syllables.nil?

    rest = pinyin
    parts = syllables.map do |syllable|
      spelled = syllable["pinyin"].to_s
      return nil unless rest.downcase.start_with?(spelled)

      part = rest[0, spelled.length] + rest[spelled.length..][/\A#{Huayu::SpokenTones::MARKED}/o].to_s
      rest = rest[part.length..]
      part
    end

    parts if rest.empty?
  end
end
