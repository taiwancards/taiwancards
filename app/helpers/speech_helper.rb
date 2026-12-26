# frozen_string_literal: true

module SpeechHelper
  def tone_shifted?(part) = part["tone"].present? && part["base_tone"].present? && part["tone"] != part["base_tone"]

  def spoken_zhuyin(part)
    return part["zhuyin"] unless tone_shifted?(part)

    Huayu::Zhuyin.apply_tone(part["zhuyin"].to_s.delete(Huayu::ReadingForms::ZHUYIN_TONES), part["tone"]) +
      base_tone_mark(part)
  end

  def spoken_pinyin(part)
    return part["pinyin"] unless tone_shifted?(part)

    Huayu::ReadingForms.marked_pinyin(part["pinyin"], part["tone"]) + base_tone_mark(part)
  end

  def spoken_word(syllables) = syllables.map { |part| Huayu::SpokenTones.plain(spoken_zhuyin(part)) }.join(" ")

  private

  def base_tone_mark(part)
    if Huayu::SpokenTones::BASE_MARKS.key?(part["base_tone"])
      Huayu::SpokenTones.mark(
        part["base_tone"]
      )
    else
      ""
    end
  end
end
