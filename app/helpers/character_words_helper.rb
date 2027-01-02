# frozen_string_literal: true

module CharacterWordsHelper
  def character_words_frame(key, place = "all", page = 1)
    page == 1 ? "words-#{key}" : "words-#{key}-#{place}-#{page}"
  end

  def character_word_tabs(listing)
    return [] if Offline.rendering? || listing.counts["all"] <= Huayu::CharacterWords::FIRST

    Huayu::CharacterWords::PLACES.select { |place| listing.counts[place].positive? }
  end
end
