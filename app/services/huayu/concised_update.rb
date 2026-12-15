# frozen_string_literal: true

module Huayu
  class ConcisedUpdate < SenseImporter
    PATH = AppData.path("huayu/concised_updates.json")
    SENTENCES = AppData.path("huayu/concised_sentences")
    EDITION = "edition"

    def initialize(path: PATH, sentences: SENTENCES, io: $stdout)
      super(path:, io:)
      @sentences = sentences
    end

    def drift? = @path.exist? && outdated.exists?

    def call
      source = ContentSource.find_by!(slug: SOURCE_SLUG)
      by_text = entries_by_text
      stats = empty_stats

      SentenceImporter.new(root: @sentences, io: @io).call
      ActiveRecord::Base.transaction do
        outdated.to_a.each { |lexeme| rewrite(lexeme, by_text.fetch(lexeme.text), source, stats) }
      end

      report(stats)
      stats
    end

    private

    def payload = @payload ||= JSON.parse(@path.read)

    def edition = payload.fetch("edition")

    def entries_by_text = payload.fetch("entries").group_by { |entry| entry["word"] }

    def outdated
      current = LexemeSense.where("lexeme_senses.data ->> ? = ?", EDITION, edition)
      Lexeme.where(kind: KINDS, text: entries_by_text.keys).where.not(id: current.select(:lexeme_id)).order(:id)
    end

    def rewrite(lexeme, entries, source, stats)
      meanings = lexeme.senses.pluck(:gloss_zh, :meanings).to_h
      links = SenseExample.where(lexeme_sense: lexeme.senses).where.not(lexeme_id: nil).pluck(:text, :lexeme_id).to_h

      import_entry(lexeme, ordered_for(lexeme, entries), source, stats)

      senses = lexeme.senses.reload.to_a
      reworded = meanings.values.first if meanings.one? && senses.one?

      senses.each do |sense|
        sense.update!(
          meanings: meanings.fetch(sense.gloss_zh, reworded || {}),
          data: sense.data.merge(EDITION => edition)
        )
        sense.examples.each { |example| example.update!(lexeme_id: links[example.text]) if links.key?(example.text) }
      end
    end
  end
end
