# frozen_string_literal: true

module Deploy
  module SyncSteps
    Step = Data.define(:name, :task, :paths, :media_paths, :code, :needs) do
      def initialize(name:, task:, paths: [], media_paths: [], code: [], needs: [])
        super
      end

      def absent? = sources.none?(&:exist?) || needs.any? { |relative| !AppData.path(relative).exist? }

      def sources
        paths.map { |relative| AppData.path(relative) } +
          media_paths.map { |relative| AppData.media_path(relative) }
      end

      def code_paths = code.map { |relative| Rails.root.join(relative) }
    end

    DICTIONARY_SOURCES = %w[
      huayu/common_words.json
      huayu/taiwan_places.json
      huayu/naer_terms.json
      huayu/taiwan_everyday.json
      huayu/medicine.json
      huayu/games.json
      huayu/song_vocabulary.json
      huayu/no_segment.json
    ]
      .freeze

    CURATED_PAGE_SOURCES = %w[
      huayu/taiwan_everyday.json
      huayu/medicine.json
      huayu/games.json
      huayu/taiwan_places.json
    ]
      .freeze

    DICTIONARY_CODE = %w[
      app/services/huayu/taiwan_everyday_importer.rb
      app/services/huayu/medicine_importer.rb
      app/services/huayu/games_importer.rb
      app/services/huayu/curated_page_importer.rb
      app/services/huayu/place_importer.rb
      app/services/huayu/common_words_importer.rb
      app/services/huayu/song_vocabulary_importer.rb
      app/services/huayu/naer_term_importer.rb
      app/services/lexemes/upserter.rb
      app/services/lexemes/bulk_upserter.rb
      app/models/lexeme.rb
    ]
      .freeze

    SEGMENTATION_SOURCES = (%w[
      huayu/bigram_frequency.json
      huayu/segmentation_vocab.json
      huayu/segmentation_names.json
      huayu/segmentation_priors.json
    ] +
      DICTIONARY_SOURCES)
      .freeze

    GLOSS_LOCALES = %w[vi de id ja].freeze

    TWFILTER_OVERLAY = %w[
      huayu/twfilter/erhua.add.txt
      huayu/twfilter/mainland_exceptions.remove.tsv
      huayu/twfilter/mainland_hard.add.tsv
      huayu/twfilter/mainland_soft.remove.tsv
      huayu/twfilter/moe_rare.add.txt
    ]
      .freeze

    STEPS = [
      Step.new(
        name: "textbook",
        task: "textbook:load",
        paths: %w[textbook],
        code: %w[
          app/services/textbook/lexeme_importer.rb
          app/services/textbook/spellings.rb
          app/services/textbook/content_check.rb
          app/services/textbook/cloze.rb
          app/services/textbook/exercise.rb
        ]
      ),
      Step.new(
        name: "textbook_lexemes",
        task: "textbook:import_lexemes",
        paths: %w[textbook],
        code: %w[
          app/services/textbook/lexeme_importer.rb
          app/services/textbook/sentence_extractor.rb
          app/services/textbook/spellings.rb
        ]
      ),
      Step.new(
        name: "content_sources",
        task: "huayu:import_sources",
        paths: %w[content_sources.json],
        code: %w[app/models/content_source.rb app/services/content_sources/importer.rb]
      ),
      Step.new(
        name: "taiwan_everyday",
        task: "huayu:import_everyday",
        paths: %w[huayu/taiwan_everyday.json],
        code: %w[
          app/services/huayu/taiwan_everyday_importer.rb
          app/services/huayu/curated_page_importer.rb
          app/services/lexemes/upserter.rb
          app/models/lexeme.rb
        ]
      ),
      Step.new(
        name: "medicine",
        task: "huayu:import_medicine",
        paths: %w[huayu/medicine.json],
        code: %w[
          app/services/huayu/medicine_importer.rb
          app/services/huayu/curated_page_importer.rb
          app/services/lexemes/upserter.rb
          app/models/lexeme.rb
        ]
      ),
      Step.new(
        name: "games",
        task: "huayu:import_games",
        paths: %w[huayu/games.json],
        code: %w[
          app/services/huayu/games_importer.rb
          app/services/huayu/curated_page_importer.rb
          app/services/lexemes/upserter.rb
          app/models/lexeme.rb
        ]
      ),
      Step.new(
        name: "naer_terms",
        task: "huayu:import_naer",
        paths: %w[huayu/naer_terms.json],
        code: %w[app/services/huayu/naer_term_importer.rb]
      ),
      Step.new(
        name: "grammar",
        task: "huayu:import_grammar",
        paths: %w[huayu/grammar_lessons.json],
        code: %w[app/services/huayu/grammar_importer.rb app/services/huayu/grammar_lessons.rb]
      ),
      Step.new(
        name: "stories",
        task: "huayu:import_stories",
        paths: %w[huayu/reading_stories.json],
        code: %w[app/services/huayu/reading_stories.rb app/models/reading_text.rb]
      ),
      Step.new(
        name: "transcript_corrections",
        task: "huayu:correct_transcripts",
        paths: %w[huayu/transcript_corrections.json],
        code: %w[app/services/huayu/sentence_correction_repair.rb app/services/huayu/transcript_corrections.rb]
      ),
      Step.new(
        name: "voiced_sentences",
        task: "huayu:mark_voiced",
        paths: %w[huayu/listening_excluded.json huayu/transcript_corrections.json huayu/sentence_rejects.jsonl],
        media_paths: %w[listening/manifest.json],
        code: %w[
          app/services/huayu/voiced_sentences.rb
          app/services/huayu/listening_clips.rb
          app/services/huayu/sentence_reject_store.rb
        ]
      ),
      Step.new(
        name: "common_words",
        task: "huayu:import_common_words",
        paths: %w[huayu/common_words.json],
        code: %w[
          app/services/huayu/common_words_importer.rb
          app/services/lexemes/bulk_upserter.rb
          app/services/lexemes/upserter.rb
        ]
      ),
      Step.new(
        name: "places",
        task: "huayu:import_places",
        paths: %w[huayu/taiwan_places.json],
        code: %w[app/services/huayu/place_importer.rb app/services/lexemes/upserter.rb]
      ),
      Step.new(
        name: "no_segment",
        task: "huayu:block_segmentation",
        paths: %w[huayu/no_segment.json],
        code: %w[app/services/huayu/segmentation_blocks.rb]
      ),
      Step.new(
        name: "song_vocabulary",
        task: "huayu:import_song_vocabulary",
        paths: %w[huayu/song_vocabulary.json],
        code: %w[app/services/huayu/song_vocabulary_importer.rb app/services/lexemes/upserter.rb]
      ),
      Step.new(
        name: "school_levels",
        task: "huayu:import_tbcl",
        paths: %w[huayu/school_levels.json] + TWFILTER_OVERLAY,
        code: %w[app/services/huayu/school_level_importer.rb]
      ),
      Step.new(
        name: "tocfl",
        task: "huayu:import_tocfl",
        paths: %w[huayu/tocfl.csv] + TWFILTER_OVERLAY,
        code: %w[app/services/huayu/tocfl_importer.rb]
      ),
      Step.new(
        name: "frequency",
        task: "huayu:import_frequency",
        paths: %w[
          dictionaries/sources/moe/frequency_table_1141208.xlsx
          dictionaries/sources/moe/hanzi_table_202209.xlsx
          huayu/school_levels.json
        ] + DICTIONARY_SOURCES,
        code: %w[app/services/huayu/frequency_importer.rb],
        needs: %w[
          dictionaries/sources/moe/frequency_table_1141208.xlsx
          dictionaries/sources/moe/hanzi_table_202209.xlsx
        ]
      ),
      Step.new(
        name: "difficulty",
        task: "huayu:compute_difficulty",
        paths: DICTIONARY_SOURCES + %w[huayu/moe_idioms.json],
        code: %w[app/services/lexemes/difficulty.rb]
      ),
      Step.new(
        name: "radicals",
        task: "huayu:import_radicals",
        paths: %w[huayu/kangxi_radicals.json huayu/moe_radicals.json],
        code: %w[app/services/huayu/radical_importer.rb]
      ),
      Step.new(
        name: "homonyms",
        task: "huayu:repair_homonyms",
        paths: CURATED_PAGE_SOURCES +
          %w[
            huayu/gloss_overrides.json
            huayu/ru_glosses.json
            huayu/vi_glosses.json
            huayu/de_glosses.json
            huayu/ind_glosses.json
            huayu/ja_glosses.json
            huayu/sense_glosses.jsonl
            huayu/school_levels.json
            textbook
          ],
        code: %w[app/services/huayu/homonym_repair.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "ru_glosses",
        task: "huayu:enrich_ru",
        paths: %w[huayu/ru_glosses.json] + CURATED_PAGE_SOURCES,
        code: %w[app/services/huayu/ru_enricher.rb app/services/huayu/curated_glosses.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "gloss_overrides",
        task: "huayu:enrich_gloss_overrides",
        paths: %w[huayu/gloss_overrides.json] + CURATED_PAGE_SOURCES,
        code: %w[app/services/huayu/gloss_override_enricher.rb app/services/huayu/curated_glosses.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "etymology_translations",
        task: "huayu:translate_etymologies",
        paths: %w[
          huayu/etymology_ru.json
          huayu/etymology_vi.json
          huayu/etymology_de.json
          huayu/etymology_ind.json
          huayu/etymology_ja.json
          huayu/etymology_en.json
          huayu/word_etymology_vi.json
          huayu/word_etymology_de.json
          huayu/word_etymology_ind.json
          huayu/word_etymology_ja.json
          huayu/word_etymology_en.json
          huayu/word_etymology_ru.json
        ],
        code: %w[app/services/huayu/etymology_translations.rb app/services/huayu/etymology_text.rb]
      ),
      Step.new(
        name: "phrase_drills",
        task: "huayu:import_phrase_drills",
        paths: %w[huayu/phrase_drills.txt huayu/bigram_frequency.json textbook],
        code: %w[
          app/services/huayu/phrase_drills_importer.rb
          app/services/huayu/phrase_levels.rb
          app/services/textbook/lexeme_importer.rb
        ]
      ),
      Step.new(
        name: "collocation_meanings",
        task: "huayu:fill_collocation_meanings",
        paths: %w[huayu/collocation_glosses.jsonl] + CURATED_PAGE_SOURCES,
        code: %w[app/services/huayu/collocation_meaning_filler.rb app/services/huayu/curated_glosses.rb] +
          DICTIONARY_CODE
      ),
      Step.new(
        name: "vi_glosses",
        task: "huayu:enrich_vi",
        paths: %w[huayu/vi_glosses.json huayu/sense_glosses.jsonl huayu/collocation_glosses.jsonl] +
          CURATED_PAGE_SOURCES,
        code: %w[app/services/huayu/locale_gloss_enricher.rb app/services/huayu/curated_glosses.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "de_glosses",
        task: "huayu:enrich_de",
        paths: %w[huayu/de_glosses.json huayu/sense_glosses.jsonl huayu/collocation_glosses.jsonl] +
          CURATED_PAGE_SOURCES,
        code: %w[app/services/huayu/locale_gloss_enricher.rb app/services/huayu/curated_glosses.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "ind_glosses",
        task: "huayu:enrich_id",
        paths: %w[huayu/ind_glosses.json huayu/sense_glosses.jsonl huayu/collocation_glosses.jsonl] +
          CURATED_PAGE_SOURCES,
        code: %w[app/services/huayu/locale_gloss_enricher.rb app/services/huayu/curated_glosses.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "ja_glosses",
        task: "huayu:enrich_ja",
        paths: %w[huayu/ja_glosses.json huayu/sense_glosses.jsonl huayu/collocation_glosses.jsonl] +
          CURATED_PAGE_SOURCES,
        code: %w[app/services/huayu/locale_gloss_enricher.rb app/services/huayu/curated_glosses.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "corpus_sentences",
        task: "huayu:sync_corpus_sentences",
        paths: %w[huayu/corpus_sentences],
        code: %w[app/services/huayu/sentence_importer.rb]
      ),
      Step.new(
        name: "sentence_meanings",
        task: "huayu:fill_sentence_meanings",
        paths: %w[huayu/sentence_glosses.jsonl huayu/ru_glosses.json],
        code: %w[app/services/huayu/sentence_meaning_filler.rb app/services/huayu/ru_enricher.rb]
      ),
      Step.new(
        name: "example_links",
        task: "huayu:link_examples",
        paths: %w[huayu/sentence_glosses.jsonl huayu/sense_glosses.jsonl],
        code: %w[app/services/huayu/example_linker.rb]
      ),
      Step.new(
        name: "chengyu",
        task: "huayu:import_chengyu",
        paths: %w[huayu/moe_idioms.json huayu/chengyu.json],
        code: %w[app/services/huayu/chengyu_importer.rb]
      ),
      Step.new(
        name: "sense_meanings",
        task: "huayu:fill_sense_meanings",
        paths: %w[
          huayu/sense_glosses.jsonl
          huayu/gloss_overrides.json
          huayu/ru_glosses.json
          huayu/chengyu.json
          textbook
        ] +
          DICTIONARY_SOURCES,
        code: %w[app/services/huayu/sense_meaning_filler.rb] + DICTIONARY_CODE
      ),
      Step.new(
        name: "parts_of_speech",
        task: "huayu:import_pos",
        paths: %w[huayu/parts_of_speech.json] + DICTIONARY_SOURCES,
        code: %w[app/services/huayu/pos_importer.rb]
      ),
      Step.new(
        name: "thesaurus",
        task: "huayu:import_thesaurus",
        paths: %w[huayu/thesaurus.json] + DICTIONARY_SOURCES,
        code: %w[app/services/huayu/thesaurus_importer.rb]
      ),
      Step.new(
        name: "liangci",
        task: "huayu:import_liangci",
        paths: %w[huayu/measure_words.json huayu/classifier_pairs.json],
        code: %w[app/services/huayu/liangci_importer.rb]
      ),
      Step.new(
        name: "authored_sentences",
        task: "huayu:sync_authored_sentences",
        paths: %w[huayu/authored_sentences.json content_sources.json],
        code: %w[app/services/huayu/authored_sentence_importer.rb app/services/huayu/curated_sentence_importer.rb]
      ),
      Step.new(
        name: "retired_words",
        task: "huayu:retire_words",
        paths: %w[huayu/word_rejects.jsonl huayu/school_levels.json huayu/tocfl.csv] +
          DICTIONARY_SOURCES +
          TWFILTER_OVERLAY,
        code: %w[
          app/services/huayu/reject_purge.rb
          app/services/huayu/reject_store.rb
          app/services/huayu/word_reject_store.rb
        ]
      ),
      Step.new(
        name: "pointers",
        task: "huayu:import_pointers",
        paths: %w[huayu/word_pointers.jsonl huayu/word_rejects.jsonl],
        code: %w[
          app/services/huayu/pointer_importer.rb
          app/services/huayu/word_pointer_store.rb
          app/services/huayu/word_reject_store.rb
        ]
      ),
      Step.new(
        name: "retired_off_taiwan",
        task: "huayu:retire_off_taiwan",
        paths: %w[huayu/sentence_rejects.jsonl huayu/collocation_rejects.jsonl],
        code: %w[
          app/services/huayu/reject_purge.rb
          app/services/huayu/reject_store.rb
          app/services/huayu/sentence_reject_store.rb
          app/services/huayu/collocation_reject_store.rb
        ]
      ),
      Step.new(
        name: "pruned_rejected_sentences",
        task: "huayu:prune_rejected_sentences",
        paths: %w[huayu/sentence_rejects.jsonl huayu/sentence_glosses.jsonl huayu/authored_sentences.json],
        code: %w[
          app/services/huayu/sentence_reject_pruner.rb
          app/services/huayu/reject_store.rb
          app/services/huayu/sentence_reject_store.rb
        ]
      ),
      Step.new(
        name: "particles",
        task: "huayu:import_particles",
        paths: %w[huayu/particles.json],
        code: %w[app/services/huayu/particle_importer.rb]
      ),
      Step.new(
        name: "segmentation",
        task: "huayu:resegment",
        paths: SEGMENTATION_SOURCES,
        code: %w[
          app/services/huayu/text_analyzer.rb
          app/services/huayu/bigram_frequency.rb
          app/services/huayu/segmentation_vocabulary.rb
          app/services/huayu/variant_forms.rb
          app/services/huayu/sentence_word_linker.rb
        ]
      ),
      Step.new(
        name: "register_mix",
        task: "huayu:register_mix",
        paths: SEGMENTATION_SOURCES + %w[content_sources.json],
        code: %w[
          app/services/lexemes/register_mix.rb
          app/services/huayu/text_analyzer.rb
          app/services/huayu/variant_forms.rb
        ]
      ),
      Step.new(
        name: "derived_levels",
        task: "huayu:derive_levels",
        paths: SEGMENTATION_SOURCES + %w[huayu/tocfl.csv],
        code: %w[
          app/services/lexemes/derived_levels.rb
          app/services/lexemes/level_scale.rb
          app/services/huayu/text_analyzer.rb
          app/services/huayu/variant_forms.rb
        ]
      ),
      Step.new(
        name: "grammar_blanks",
        task: "huayu:grammar_blanks",
        paths: SEGMENTATION_SOURCES +
          %w[
            huayu/grammar_lessons.json
            huayu/chengyu.json
            huayu/school_levels.json
            huayu/tocfl.csv
            huayu/word_pointers.jsonl
            huayu/word_rejects.jsonl
            textbook
          ],
        code: %w[
          app/services/huayu/grammar_blanks.rb
          app/services/huayu/grammar_importer.rb
          app/services/huayu/grammar_lessons.rb
        ]
      ),
      Step.new(
        name: "place_gazetteer",
        task: "huayu:import_place_gazetteer",
        needs: %w[huayu/places.jsonl],
        paths: %w[huayu/places.jsonl] + SEGMENTATION_SOURCES,
        code: %w[app/services/huayu/place_gazetteer_importer.rb app/services/huayu/place_trust.rb]
      )
    ].freeze

    ALWAYS = {
      "google_scopes" => -> {
        pending = User.where(google_scopes: nil).where.not(google_refresh_token: nil)
        next :skipped if pending.none?

        pending.find_each do |user|
          Google::DriveClient.new(user).sync_scopes!
        rescue StandardError => e
          warn("google_scopes could not read scopes for user #{user.id}: #{e.class}: #{e.message}")
        end

        :ran
      },
      "china_markers" => -> {
        importer = Huayu::ChinaMarkerImporter.new
        next :skipped unless importer.drift?

        importer.call
        :ran
      },
      "taiwan_only" => -> {
        purge = Huayu::ChinaVocabularyPurge.new
        next :skipped unless purge.drift?

        purge.call
        :ran
      },
      "kind_merge" => -> {
        merge = Lexemes::KindMerge.new
        next :skipped unless merge.drift?

        merge.call
        :ran
      },
      "respelled_words" => -> {
        merge = Lexemes::KindMerge.new
        next :skipped unless merge.misspelled?

        merge.respell
        :ran
      },
      "missing_readings" => -> {
        missing = Huayu::MissingReadings.new
        next :skipped unless missing.drift?

        missing.call
        :ran
      },
      "component_links" => -> {
        linker = Huayu::ComponentLinker.new
        next :skipped unless linker.drift?

        linker.call
        :ran
      },
      "reading_links" => -> {
        linker = Huayu::ReadingLinker.new
        next :skipped unless linker.drift?

        linker.call
        :ran
      },
      "reading_order" => -> {
        order = Lexemes::ReadingOrder.new
        next :skipped unless order.drift?

        $stdout.puts(order.call.to_s)
        :ran
      },
      "reading_overrides" => -> {
        overrides = Huayu::ReadingOverrides.new
        next :skipped unless overrides.drift?

        overrides.call
        :ran
      },
      "moe_senses" => -> {
        importer = Huayu::SenseImporter.new
        update = Huayu::ConcisedUpdate.new
        next :skipped unless importer.drift? || update.drift?

        importer.fill_missing
        update.call if update.drift?
        Huayu::SenseMeaningFiller.new.call
        GLOSS_LOCALES.each { |locale| Huayu::LocaleGlossEnricher.new(locale:).call }
        Huayu::ExampleLinker.new.call
        Huayu::SentenceMeaningFiller.new.call
        :ran
      },
      "sense_order" => -> {
        order = Lexemes::SenseOrder.new
        next :skipped unless order.drift?

        order.call
        :ran
      },
      "concised_senses" => -> {
        repair = Huayu::ConcisedSenseRepair.new
        next :skipped unless repair.drift?

        $stdout.puts(repair.call.to_s)
        :ran
      },
      "gloss_text" => -> {
        repair = Huayu::GlossRepair.new
        next :skipped unless repair.drift?

        $stdout.puts(repair.call.to_s)
        :ran
      },
      "etymology_structure" => -> {
        Huayu::CharacterEnricher.new.repair_overrides.zero? ? :skipped : :ran
      },
      "etymology_text" => -> {
        repair = Huayu::EtymologyRepair.new
        next :skipped unless repair.drift?

        $stdout.puts(repair.call.to_s)
        :ran
      },
      "cangjie_codes" => -> {
        repair = Huayu::CangjieRepair.new
        next :skipped unless repair.drift?

        $stdout.puts(repair.call.to_s)
        :ran
      },
      "notices" => -> {
        importer = Huayu::NoticeImporter.new
        next :skipped unless importer.drift?

        $stdout.puts(importer.call.to_s)
        :ran
      },
      "sentence_brackets" => -> {
        repair = Huayu::SentenceBracketRepair.new
        next :skipped unless repair.drift?

        $stdout.puts(repair.call.to_s)
        :ran
      },
      "sentence_markup" => -> {
        repair = Huayu::SentenceMarkupRepair.new
        next :skipped unless repair.drift?

        $stdout.puts(repair.call.to_s)
        :ran
      },
      "sentence_profiles" => -> {
        scope = Huayu::SentenceProfiler.vocabulary_drift? ? nil : Huayu::SentenceProfiler.stale
        next :skipped if scope && !scope.exists?

        Huayu::SentenceProfiler.new(scope: scope).call
        Huayu::SentenceProfiler.remember_vocabulary!
        :ran
      },
      "characters" => -> {
        supplementer = Huayu::CharacterSupplementer.new
        next :skipped unless supplementer.drift?

        supplementer.call
        Huayu::CharacterEnricher.new.call
        Huayu::GlossOverrideEnricher.new.call
        GLOSS_LOCALES.each { |locale| Huayu::LocaleGlossEnricher.new(locale:).call }
        Huayu::ReadingOverrides.new(io: StringIO.new).call
        :ran
      },
      "character_glosses" => -> {
        repair = Huayu::CharacterGlossRepair.new
        next :skipped unless repair.drift?

        $stdout.puts(repair.call.to_s)
        :ran
      },
      "search_index" => -> {
        index = Lexemes::SearchIndex.new
        next :skipped unless index.drift?

        $stdout.puts(index.call.to_s)
        :ran
      },
      "admin_rights" => -> {
        result = Accounts::Owner.new.call
        next :skipped unless result.changed?

        $stdout.puts(result.to_s)
        :ran
      },
      "flag_restricted" => -> {
        flagger = Huayu::RestrictedFlagger.new
        next :skipped unless flagger.drift?

        flagger.call
        :ran
      },
      "sentence_case" => -> {
        caser = Lexemes::SentenceCase.new
        next :skipped unless caser.drift?

        caser.call
        :ran
      },
      "landing_counts" => -> {
        Site::Counts.warm!
        :ran
      },
      "syllable_index" => -> {
        Pronunciation::SyllableIndex.refresh
        Pronunciation::Catalog.refresh
        :ran
      },
      "prune_activity" => -> {
        ActivityEvent.prune_all.zero? ? :skipped : :ran
      }
    }.freeze

    WARMING = %w[landing_counts syllable_index prune_activity google_scopes].freeze
    ACCOUNT = (WARMING + %w[admin_rights respelled_words]).freeze
    USER_TABLE_STEPS = %w[stories].freeze

    FILLERS = %w[
      Huayu::GlossOverrideEnricher
      Huayu::SenseMeaningFiller
      Huayu::CollocationMeaningFiller
      Huayu::ChengyuImporter
      Huayu::PosImporter
      Huayu::LiangciImporter
      Huayu::ThesaurusImporter
      Lexemes::RegisterMix
    ]
      .freeze
  end
end
