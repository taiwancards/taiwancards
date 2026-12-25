# frozen_string_literal: true

module ZhuyinHelper
  TONES = %w[ˊ ˇ ˋ ˪ ˫].freeze
  CHECKED = %w[ㆴ ㆵ ㆶ ㆷ].freeze
  NEUTRAL = "˙"
  HAN = /\p{Han}/

  def zhuyin_ruby(text, zhuyin, css: nil, context: :entry, marks: nil)
    chars = text.to_s.chars
    syllables = zhuyin.to_s.split(/[[:space:]]+/).reject(&:empty?)
    readable = chars.map { |char| syllables.size == chars.size || char.match?(HAN) }

    aligned = syllables.size == readable.count(true) && (syllables.any? || chars.empty?)
    return tag.span(text, lang: "zh-TW", class: css) unless aligned

    queue = syllables.dup
    pairs = chars.zip(readable).each_with_index.map { |(char, read), at|
      read ? zhuyin_ruby_pair(char, queue.shift, marks&.[](at)) : char
    }
    tag.span(
      mandarin_characters(text.to_s, pairs),
      lang: "zh-TW",
      class: class_names("zy-run", zhuyin_run_class(context), css)
    )
  end

  def zhuyin_bare(text, css: nil, context: :entry)
    chars = text.to_s.chars
    return tag.span(text, lang: "zh-TW", class: css) unless chars.any? { |char| char.match?(HAN) }

    bases = chars.map { |char| char.match?(HAN) ? tag.span(char, class: "base") : char }
    tag.span(
      tag.ruby(safe_join(bases), class: "zy"),
      lang: "zh-TW",
      class: class_names("zy-run", zhuyin_run_class(context), css)
    )
  end

  def headline_reading(reading)
    zhuyin = reading.to_h["zhuyin"].to_s.strip
    pinyin = reading.to_h["pinyin"].to_s.strip
    return [reading_text(zhuyin), "zhuyin"] if zhuyin.present?

    [(reading_text(pinyin) if pinyin.present?), ("pinyin" if pinyin.present?)]
  end

  def reading_text(value)
    parts = Huayu::SpokenTones.parts(value)
    return value unless parts.any?(&:last)

    latin = value.match?(/\p{Latin}/)
    safe_join(parts.map { |text, based| based ? base_tone_tag(text, latin:) : text })
  end

  def said_text(text, zhuyin: nil, pinyin: nil)
    spoken = Huayu::SpokenTones.pair(text.to_s, zhuyin, pinyin)
    reading_text(zhuyin ? spoken.first : spoken.last)
  end

  def base_tone_tag(mark, latin: false) = tag.span(mark, class: class_names("tone-base", "tone-base-latin" => latin))

  def sentence_readings(sentences)
    @sentence_readings ||= {}
    missing = Array(sentences).compact_blank.uniq - @sentence_readings.keys
    @sentence_readings.merge!(Huayu::SentenceReadings.new.call(missing)) if missing.any?

    @sentence_readings
  end

  def reading_lines(sentence, line: sentence_readings([sentence])[sentence])
    return if line.nil?

    safe_join(
      [
        (tag.div(reading_text(line.zhuyin), class: "zy-line", lang: "zh-TW") if line.zhuyin.present?),
        (tag.div(reading_text(line.pinyin), class: "py-line", lang: "zh-Latn") if line.pinyin.present?)
      ].compact
    )
  end

  def zhuyin_position_for(context)
    return "right" if context == :entry || vertical_text?

    current_user&.zhuyin_position || "right"
  end

  def vertical_text?
    current_user&.vertical_text? || false
  end

  def text_flow_class
    vertical_text? ? "zh-vertical" : nil
  end

  CLIP_DIR = Rails.root.join("public/zhuyin")

  def self.clip_symbols
    @clip_symbols ||= CLIP_DIR.glob("*.opus").to_set { |path| path.basename(".opus").to_s }.freeze
  end

  def zhuyin_clip(symbol)
    symbol = symbol.to_s.strip
    return if symbol.length != 1

    "/zhuyin/#{symbol}.opus" if ZhuyinHelper.clip_symbols.include?(symbol)
  end

  def zhuyin_clips(text)
    text.to_s.strip.chars.filter_map { |char|
      clip = zhuyin_clip(char)
      [char, clip] if clip
    }
  end

  READINGS_COOKIE = "readings"
  READINGS = %w[off zhuyin pinyin].freeze
  DEFAULT_READINGS = "zhuyin"

  def html_preference_classes
    class_names(
      "no-zhuyin" => !show_zhuyin?,
      "no-pinyin" => !show_pinyin?
    )
  end

  def readings_mode
    chosen = cookies[READINGS_COOKIE].to_s

    READINGS.include?(chosen) ? chosen : DEFAULT_READINGS
  end

  def show_zhuyin? = readings_mode != "off"

  def show_pinyin? = readings_mode == "pinyin"

  private

  def zhuyin_run_class(context)
    zhuyin_position_for(context) == "over" ? "zy-over" : "zy-right"
  end

  def zhuyin_ruby_pair(char, syllable, mark = nil)
    base = syllable[Huayu::SpokenTones::MARKED]&.delete(Huayu::SpokenTones::BASE)
    syllable = Huayu::SpokenTones.plain(syllable)
    neutral = syllable.start_with?(NEUTRAL)
    letters = neutral ? syllable.delete_prefix(NEUTRAL) : syllable
    tone = letters[-1] if TONES.include?(letters[-1]) || CHECKED.include?(letters[-1])
    letters = letters[0..-2] if tone

    tag.ruby(class: class_names("zy", mark)) do
      safe_join(
        [
          tag.span(char, class: "base"),
          tag.rp("("),
          zhuyin_ruby_text(letters, tone, neutral, base),
          tag.rp(")")
        ]
      )
    end
  end

  def zhuyin_ruby_text(letters, tone, neutral, base = nil)
    tag.rt(class: class_names("neutral" => neutral, "checked" => CHECKED.include?(tone))) do
      safe_join(
        [
          (tag.span(NEUTRAL, class: "t0") if neutral),
          letters,
          (tag.span(tone, class: "t") if tone),
          (base_tone_tag(base) if base)
        ].compact
      )
    end
  end
end
