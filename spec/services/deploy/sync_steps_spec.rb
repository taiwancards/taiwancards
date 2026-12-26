# frozen_string_literal: true

require "rails_helper"
require "rake"

RSpec.describe Deploy::SyncSteps do
  before(:all) { Rails.application.load_tasks unless Rake::Task.task_defined?("deploy:sync") }

  def step(name) = described_class::STEPS.find { |candidate| candidate.name == name }

  it "can tell for every step whether its sources changed" do
    described_class::STEPS.each do |step|
      expect(step.paths + step.media_paths).not_to(
        be_empty,
        "#{step.name} names no source file, so Deploy::SyncGuard cannot skip it and it would rewrite rows on every deploy"
      )
    end
  end

  it "gives new words their frequency and difficulty whenever a file that adds words changes" do
    %w[frequency difficulty].each { |name| expect(step(name).paths).to(include(*described_class::DICTIONARY_SOURCES)) }
  end

  it "re-runs every tokenization step when the rule for which 臺 means Taiwan changes" do
    %w[segmentation register_mix derived_levels].each do |name|
      expect(step(name).code).to(include("app/services/huayu/variant_forms.rb"), "#{name} tokenizes through it")
    end
  end

  it "names a task that exists for every step" do
    described_class::STEPS.each do |step|
      expect(Rake::Task.task_defined?(step.task)).to(be(true), "#{step.name} points at a missing #{step.task}")
    end
  end

  it "fingerprints code that exists" do
    described_class::STEPS.each do |step|
      expect(step.code_paths.reject(&:exist?)).to(be_empty, "#{step.name} fingerprints a missing file")
    end
  end

  it "re-asserts the gloss overrides whenever a page importer can have overwritten them" do
    expect(step("gloss_overrides").paths).to(include(*described_class::CURATED_PAGE_SOURCES))
  end

  it "re-runs every step that reads a curated page file when one of them changes" do
    %w[ru_glosses collocation_meanings vi_glosses de_glosses ind_glosses].each do |name|
      expect(step(name).paths).to(include(*described_class::CURATED_PAGE_SOURCES), "#{name} defers to the page files")
      expect(step(name).code).to(include("app/services/huayu/curated_glosses.rb"), "#{name} reads them through it")
    end
  end

  it "lays the reviewed glosses over the words again whenever the code that imports the words changes" do
    importers = %w[taiwan_everyday medicine games naer_terms common_words places song_vocabulary]
    writers = importers.flat_map { |name| step(name).code }.uniq

    %w[
      homonyms
      ru_glosses
      gloss_overrides
      collocation_meanings
      vi_glosses
      de_glosses
      ind_glosses
      ja_glosses
      sense_meanings
    ]
      .each do |name|
        expect(step(name).code).to(include(*writers), "#{name} would leave the imported glosses in place")
      end
  end

  it "keeps the deploy list of curated pages the same as the one the services read" do
    expect(described_class::CURATED_PAGE_SOURCES).to(match_array(Huayu::CuratedGlosses::PATHS))
  end

  it "re-asserts the sentence store when another writer of sentence meanings changes" do
    expect(step("sentence_meanings").code).to(include("app/services/huayu/ru_enricher.rb"))
    expect(step("sentence_meanings").paths).to(include("huayu/ru_glosses.json"))
  end

  it "adds the picked corpus sentences before their translations are filled and rejected ones are pruned" do
    names = described_class::STEPS.map(&:name)

    expect(names.index("corpus_sentences")).to(be < names.index("sentence_meanings"))
    expect(names.index("corpus_sentences")).to(be < names.index("pruned_rejected_sentences"))
  end

  it "rebuilds the drill phrase links after every textbook import that appends to them" do
    names = described_class::STEPS.map(&:name)

    expect(names.index("phrase_drills")).to(be > names.index("textbook_lexemes"))
    expect(step("phrase_drills").paths).to(include(*step("textbook_lexemes").paths))
    expect(step("phrase_drills").code).to(include(*step("textbook_lexemes").code.grep(/lexeme_importer/)))
  end

  it "gives a newly supplemented character the glosses and readings the earlier steps could not" do
    ran = []
    allow(Huayu::CharacterSupplementer).to(receive(:new).and_return(double(drift?: true, call: nil)))
    allow(Huayu::CharacterEnricher).to(receive(:new).and_return(double(call: nil)))
    allow(Huayu::GlossOverrideEnricher).to(receive(:new).and_return(double(call: nil)))
    allow(Huayu::LocaleGlossEnricher).to(receive(:new)) { |locale:|
      double.tap { |step| allow(step).to(receive(:call) { ran << locale }) }
    }
    allow(Huayu::ReadingOverrides).to(
      receive(:new) { double.tap { |step| allow(step).to(receive(:call) { ran << "readings" }) } }
    )

    expect(described_class::ALWAYS.fetch("characters").call).to(eq(:ran))
    expect(ran).to(eq([*described_class::GLOSS_LOCALES, "readings"]))
  end

  it "names every language that has a gloss step" do
    tasks = described_class::STEPS.map(&:task).grep(/\Ahuayu:enrich_[a-z]{2}\z/) - %w[huayu:enrich_ru]

    expect(tasks).to(match_array(described_class::GLOSS_LOCALES.map { |locale| "huayu:enrich_#{locale}" }))
  end

  it "derives the register mix only when the sources that feed it change" do
    expect(step("register_mix").paths).to(include("content_sources.json"))
  end

  it "re-runs the page importers when the code they share changes" do
    %w[taiwan_everyday medicine games].each do |name|
      expect(step(name).code).to(
        include("app/services/huayu/curated_page_importer.rb", "app/services/lexemes/upserter.rb")
      )
    end
  end

  it "re-asserts the curated readings right after the usage order has been applied" do
    names = described_class::ALWAYS.keys

    expect(names.index("reading_overrides")).to(eq(names.index("reading_order") + 1))
  end

  it "loads the current China markers and removes China vocabulary on every sync, after every importer" do
    names = described_class::ALWAYS.keys
    expect(names.index("taiwan_only")).to(eq(names.index("china_markers") + 1))
    expect(described_class::ACCOUNT).not_to(include("taiwan_only"))
    expect(described_class::ACCOUNT).to(include("respelled_words"))
  end

  it "gives new words their dictionary senses before the senses are ordered" do
    names = described_class::ALWAYS.keys
    expect(names.index("sense_order")).to(eq(names.index("moe_senses") + 1))
  end

  it "links new words to their characters before their readings are marked" do
    names = described_class::ALWAYS.keys
    expect(names.index("reading_links")).to(eq(names.index("component_links") + 1))
  end

  it "keeps a step that only warms apart from one that rewrites content" do
    expect(described_class::ALWAYS.keys - described_class::WARMING).not_to(be_empty)
    expect(described_class::ALWAYS.keys).to(include(*described_class::ACCOUNT))
  end

  it "retires rejected words after every step that creates lexemes and before the ones derived from them" do
    names = described_class::STEPS.map(&:name)
    creators = %w[
      textbook_lexemes
      taiwan_everyday
      medicine
      games
      naer_terms
      common_words
      places
      song_vocabulary
      phrase_drills
      chengyu
      authored_sentences
    ]
    derived = %w[segmentation register_mix derived_levels]

    creators.each do |name|
      expect(names.index(name)).to(be < names.index("retired_words"), "#{name} could recreate a rejected entry")
    end

    derived.each { |name|
      expect(names.index(name)).to(be > names.index("retired_words"), "#{name} would see stale rows")
      expect(names.index(name)).to(be > names.index("retired_off_taiwan"), "#{name} would see stale rows")
      expect(names.index(name)).to(be > names.index("pruned_rejected_sentences"), "#{name} would see stale rows")
    }
  end

  it "repairs homonym headlines after every writer of headlines and before the enrichers and the sense filler" do
    names = described_class::STEPS.map(&:name)
    %w[taiwan_everyday medicine games common_words places song_vocabulary textbook_lexemes].each do |name|
      expect(names.index(name)).to(be < names.index("homonyms"), "#{name} writes headlines")
    end

    %w[ru_glosses gloss_overrides sense_meanings collocation_meanings vi_glosses de_glosses ind_glosses ja_glosses]
      .each do |name|
        expect(names.index(name)).to(be > names.index("homonyms"), "#{name} must see the repaired headlines")
      end
  end

  it "re-runs the homonym repair and the sense filler when a page file changes" do
    expect(step("homonyms").paths).to(include(*described_class::CURATED_PAGE_SOURCES))
    expect(step("sense_meanings").paths).to(include(*described_class::CURATED_PAGE_SOURCES))
  end

  it "copies entry glosses to single senses after every step that writes them and whenever their files change" do
    names = described_class::STEPS.map(&:name)

    %w[textbook_lexemes naer_terms common_words places song_vocabulary ru_glosses gloss_overrides chengyu]
      .each do |name|
        expect(names.index("sense_meanings")).to(be > names.index(name), "#{name} writes entry glosses")
        written = step(name).paths - %w[huayu/moe_idioms.json huayu/moe_revised.jsonl]
        expect(step("sense_meanings").paths).to(include(*written), "#{name} reads a file the filler ignores")
      end
  end

  it "marks the blanks of grammar cards after every step that changes the grammar or the dictionary" do
    names = described_class::STEPS.map(&:name)
    writers = %w[
      textbook_lexemes
      taiwan_everyday
      medicine
      games
      naer_terms
      grammar
      common_words
      places
      song_vocabulary
      school_levels
      tocfl
      chengyu
      retired_words
      pointers
      segmentation
    ]

    writers.each { |name| expect(names.index("grammar_blanks")).to(be > names.index(name), "#{name} runs too late") }
    expect(step("grammar_blanks").paths).to(
      include("huayu/grammar_lessons.json", *described_class::SEGMENTATION_SOURCES)
    )
  end
end
