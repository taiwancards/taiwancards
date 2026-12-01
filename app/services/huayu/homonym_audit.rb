# frozen_string_literal: true

module Huayu
  class HomonymAudit
    Row = Data.define(:file, :text, :gloss)
    Report = Data.define(:undecided, :suspicious)

    STOPWORDS = %w[
      the
      and
      for
      with
      from
      that
      this
      into
      onto
      off
      out
      over
      under
      about
      also
      very
      more
      most
      less
      one
      ones
      someone
      something
      thing
      things
      way
      kind
      sort
      used
      use
      using
      its
      it's
      not
      you
      your
      are
      was
      were
      been
      being
      has
      have
      had
      having
      can
      could
      will
      would
      should
      may
      might
      to
      of
      in
      on
      at
      by
      as
      or
      an
      a
      be
      is
      do
      does
      did
    ]
      .to_set
      .freeze

    def initialize(paths: CuratedGlosses::PATHS)
      @paths = paths
    end

    def call
      rows = entries
      words = Lexeme
        .where(kind: Lexeme::DICTIONARY_KINDS, text: rows.map { |row| row[:entry]["text"] }.uniq)
        .includes(:senses)
        .order(:kind)
        .group_by(&:text)
        .transform_values(&:first)

      undecided = []
      suspicious = []
      rows.each do |row|
        entry = row[:entry]
        word = words[entry["text"]]
        next if word.nil?

        line = Row.new(file: row[:file], text: entry["text"], gloss: entry["en"].to_s)
        if !entry.key?("homonym")
          undecided << line if word.dictionary_word?
        elsif entry["homonym"] == false && unrelated?(entry["en"], word)
          suspicious << line
        end
      end

      Report.new(undecided:, suspicious:)
    end

    def self.content_words(text)
      text
        .to_s
        .downcase
        .scan(/[[:alpha:]]+/)
        .reject { |token| token.length < 3 || STOPWORDS.include?(token) }
        .map { |token| stem(token) }
        .to_set
    end

    def self.stem(token) = token.sub(/(?:ings?|ed|es|s)\z/, "").presence || token

    private

    def unrelated?(gloss, word)
      senses = word.senses.filter_map { |sense| sense.meanings["en"].presence }
      return false if senses.empty?

      mine = self.class.content_words(gloss)
      return false if mine.empty?

      senses.none? { |sense| self.class.content_words(sense).intersect?(mine) }
    end

    def entries
      @paths.flat_map do |relative|
        file = Pathname(relative).absolute? ? Pathname(relative) : AppData.path(relative)
        next [] unless file.exist?

        parsed = JSON.parse(file.read)
        rows = parsed.is_a?(Array) ? parsed : parsed.map { |text, data| data.merge("text" => text) }
        rows.filter_map { |entry| {file: relative.to_s, entry:} if entry.is_a?(Hash) && entry["text"].present? }
      end
    end
  end
end
