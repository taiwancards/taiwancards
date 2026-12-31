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

  it "keeps the chain of steps that write words in the order they run" do
    names = described_class::STEPS.map(&:name)

    expect(described_class::CHAIN).to(eq(names & described_class::CHAIN))
    expect(described_class.after("liangci")).to(eq(%w[retired_words pointers]))
    expect(described_class.after("fonts")).to(be_empty)
  end

  it "lays the reviewed texts and the official tables over every importer, never the other way round" do
    importers = %w[
      textbook_lexemes
      taiwan_everyday
      medicine
      games
      naer_terms
      medical_terms
      common_words
      places
      song_vocabulary
      tocfl
      chengyu
      phrase_drills
    ]
    reviewed = %w[
      homonyms
      ru_glosses
      gloss_overrides
      collocation_meanings
      vi_glosses
      de_glosses
      ind_glosses
      ja_glosses
      sentence_meanings
      sense_meanings
      parts_of_speech
      liangci
    ]

    importers.each { |name| expect(described_class.after(name)).to(include(*reviewed), "#{name} writes last") }
    expect(described_class.after("textbook_lexemes")).to(include("phrase_drills"))

    fillers = described_class::FILLERS
    expect(fillers.index("Huayu::ChengyuImporter")).to(be < fillers.index("Huayu::RuEnricher"))
    expect(fillers.index("Huayu::RuEnricher")).to(be < fillers.index("Huayu::GlossOverrideEnricher"))
  end

  it "adds the picked corpus sentences before their translations are filled and rejected ones are pruned" do
    names = described_class::STEPS.map(&:name)

    expect(names.index("corpus_sentences")).to(be < names.index("sentence_meanings"))
    expect(names.index("corpus_sentences")).to(be < names.index("pruned_rejected_sentences"))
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
      medical_terms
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
    %w[taiwan_everyday medicine games common_words places song_vocabulary textbook_lexemes chengyu].each do |name|
      expect(names.index(name)).to(be < names.index("homonyms"), "#{name} writes headlines")
    end

    %w[ru_glosses gloss_overrides sense_meanings collocation_meanings vi_glosses de_glosses ind_glosses ja_glosses]
      .each do |name|
        expect(names.index(name)).to(be > names.index("homonyms"), "#{name} must see the repaired headlines")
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
      medical_terms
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
