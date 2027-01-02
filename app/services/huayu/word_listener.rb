# frozen_string_literal: true

require "open3"

module Huayu
  class WordListener
    SCRIPT = Rails.root.join("app/services/huayu/word_listener.py")
    COMMAND = ["uv", "run", "--quiet", "--no-project", "--python", "3.12", "--with", "mlx-whisper", "python"].freeze
    MARKS = /[\p{P}\p{S}\s]/
    TONES = /[ˊˇˋ˙\s]/

    def heard(word, paths)
      return [] if paths.empty?

      paths.zip(transcripts(paths)).filter_map { |path, texts| path if texts.all? { |text| same?(word, text) } }
    end

    private

    def transcripts(paths)
      output, errors, status = Open3.capture3(*COMMAND, SCRIPT.to_s, *paths.map(&:to_s))
      raise("the speech recognizer failed: #{errors.lines.last}") unless status.success?

      JSON.parse(output.lines.last)
    end

    def same?(word, text)
      said = text.gsub(MARKS, "")
      spelled?(word, said) || (sound(said).present? && sound(said) == sound(word))
    end

    def spelled?(word, said)
      said.length == word.length &&
        said.each_char.zip(word.each_char).all? { |heard, char|
          heard == char || SimpToTrad.options(heard).include?(char)
        }
    end

    def sound(text) = WordClipBuilder.zhuyin_of(SimpToTrad.convert(text).first)&.gsub(TONES, "")
  end
end
