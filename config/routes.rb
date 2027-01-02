# frozen_string_literal: true

Rails.application.routes.draw do
  get("up" => "rails/health#show", :as => :rails_health_check)
  get("auth/google_oauth2/callback", to: "omniauth_callbacks#google_oauth2")
  post("auth/google_oauth2/callback", to: "omniauth_callbacks#google_oauth2")
  get("auth/failure", to: "omniauth_callbacks#failure")
  get("audio/moe/notice", to: "moe_clips#notice", as: :moe_notice)
  get("audio/moe/:scope/:id", to: "moe_clips#show", as: :moe_clip, constraints: {scope: /chars|words/, id: /[0-9A-Z]+/})
  get(
    "audio/cns/:voice/:key",
    to: "cns_clips#show",
    as: :cns_clip,
    constraints: {voice: /female|male/, key: /[a-z]{1,6}[1-5]?/}
  )
  get("configurations/:platform", to: "configurations#show", as: :path_configuration, defaults: {format: :json})
  get("export", to: "llm_exports#show", as: :llm_export, defaults: {format: :json})
  get("characters/:text/strokes", to: "characters#strokes", as: :character_strokes, constraints: {text: %r{[^/]+}})
  get("pronunciation/health", to: "pronunciation#health", defaults: {format: :json})
  post("pronunciation/grade", to: "pronunciation#grade", defaults: {format: :json})
  post("scans", to: "scans#create", as: :scans, defaults: {format: :json})
  post("scans/words", to: "scans#words", as: :scan_words)
  get("scans/:id", to: "scans#show", as: :scan, defaults: {format: :json}, constraints: {id: /\d+/})
  patch("scans/:id", to: "scans#update", constraints: {id: /\d+/})
  get("pronunciation/thresholds", to: "pronunciation#thresholds", defaults: {format: :json})
  get(
    "pronunciation/templates/:key",
    to: "pronunciation#template",
    as: :pronunciation_template,
    defaults: {format: :json},
    constraints: {key: /[a-z]+[1-5]/}
  )
  get("listening/clips/:id", to: "media_clips#show", defaults: {collection: "listening"}, as: :listening_clip)
  get(
    "course/countries/:lang",
    to: "course#countries",
    as: :course_countries,
    defaults: {format: :json},
    constraints: {lang: Locales::PATTERN}
  )
  if Rails.env.development?
    mount(Rack::Files.new(Huayu::TocflBundles.source_root.to_s), at: "/#{Huayu::TocflBundles::ASSET_MOUNT}")
    mount(Rack::Files.new(Huayu::TocflBundles.audio_root.to_s), at: "/#{Huayu::TocflBundles::MEDIA_MOUNT}")
    mount(Rack::Files.new(Huayu::TocflBundles.papers_root.to_s), at: "/#{Huayu::TocflBundles::PAPER_MOUNT}")
  end

  get("word_clips/:id", to: "media_clips#show", defaults: {collection: "words"}, as: :word_clip)
  get("n/:token", to: "newsletter_clicks#show", as: :newsletter_click, constraints: {token: %r{[^/]+}})
  get("l/:token", to: "mail_links#show", as: :mail_link, constraints: {token: %r{[^/]+}})
  post("l/:token", to: "mail_links#create", constraints: {token: %r{[^/]+}})
  get("u/:token", to: "mail_unsubscribes#show", as: :mail_unsubscribe, constraints: {token: %r{[^/]+}})
  post("u/:token", to: "mail_unsubscribes#create", constraints: {token: %r{[^/]+}})
  post("reminders/run", to: "reminders#run", as: :reminders_run)
  post("hit", to: "page_views#create", as: :page_view)
  get(
    "unsubscribe/:token",
    to: "newsletter_unsubscribes#show",
    as: :newsletter_unsubscribe,
    constraints: {token: %r{[^/]+}}
  )
  post("unsubscribe/:token", to: "newsletter_unsubscribes#create", constraints: {token: %r{[^/]+}})
  mount(SolidErrors::Engine, at: "/admin/errors", as: :solid_errors, constraints: AdminSession)
  get("newsletter_images/:id", to: "admin/newsletter_images#show", as: :newsletter_image, constraints: {id: /\d+/})
  mount(LetterOpenerWeb::Engine, at: "/letter_opener") if Rails.env.development?
  get("tones/refill", to: "tones#refill", as: :tones_refill, defaults: {format: :json})
  get("manifest", to: "web_manifests#show", as: :pwa_manifest, defaults: {format: :json})
  get(".well-known/assetlinks.json", to: "asset_links#show", as: :asset_links, format: false)
  get("sw.js", to: "offline#worker", as: :service_worker)
  get("sitemap", to: "sitemaps#index", as: :sitemap, defaults: {format: :xml})
  get(
    "sitemaps/:name.xml.gz",
    to: "sitemaps#show",
    as: :sitemap_section,
    format: false,
    constraints: {name: /[a-z]+(?:-\d+)?/}
  )

  post("locale/:code", to: "locales#update", as: :locale, constraints: {code: Locales::PATTERN})
  put("time_zone", to: "time_zones#update", as: :time_zone)
  get("changelog/news", to: "changelog#news", as: :changelog_news)
  patch("changelog/seen", to: "changelog#seen", as: :changelog_seen, defaults: {format: :json})

  get(
    "textbook/audio/:name",
    to: "textbook_audio#show",
    as: :textbook_audio,
    constraints: {name: /[A-Z0-9-]+\.mp3/},
    format: false
  )

  get("research_:edition", to: "research#show", as: :research, constraints: {edition: /tw|cn/})
  scope(
    "research_:edition",
    module: "research",
    as: "research",
    constraints: {edition: /tw|cn/},
    defaults: {format: :json}
  ) do
    post("participants", to: "participants#create", as: :participants)
    patch("participants/:token", to: "participants#update", as: :participant, constraints: {token: /[A-Za-z0-9]+/})
    post(
      "participants/:token/finish",
      to: "participants#finish",
      as: :participant_finish,
      constraints: {token: /[A-Za-z0-9]+/}
    )
    post(
      "participants/:token/contact",
      to: "contacts#create",
      as: :participant_contact,
      constraints: {token: /[A-Za-z0-9]+/}
    )
    get("batch", to: "batches#show", as: :batch)
    put("ratings", to: "ratings#update", as: :ratings)
  end

  scope("(:locale)", locale: Locales::PATTERN) do
    to_localized = -> (&suffix) do
      redirect do |params, _request|
        code = Locales.known?(params[:locale]) ? params[:locale] : Locales::DEFAULT
        "/#{code}#{suffix.call(params)}"
      end
    end

    root("landing#show")

    get("login", to: "sessions#new")
    get("login/examples", to: "sessions#examples", as: :login_examples)
    get("login/code", to: "sign_in_codes#show", as: :login_code)
    post("login/code", to: "sign_in_codes#create")
    post("login/code/verify", to: "sign_in_codes#verify", as: :login_code_verify)
    delete("logout", to: "sessions#destroy")

    get("licenses", to: "pages#licenses")
    get("support", to: "pages#support")
    get("changelog", to: "changelog#index", as: :changelog)
    get("privacy", to: "pages#privacy_policy")
    get("terms", to: "pages#terms_of_service")
    get("menu", to: "pages#menu")
    get("offline", to: "offline#show", as: :offline)
    get("offline/browse", to: "offline#browse", as: :offline_browse)
    get("offline/fallback", to: "offline#fallback", as: :offline_fallback)

    namespace(:admin) do
      resources(:users, only: %i[index show update destroy])
      resources(:content_sources, only: %i[index update])

      get("activity", to: "activity#index")
      get("funnel", to: "funnel#index")
      get("reminders", to: "reminders#index")
      patch("reminders", to: "reminders#update")
      get("mail", to: "mail#index")
      get("reviews", to: "reviews#index")
      get("course", to: "course#index")
      get("traffic", to: "traffic#index")
      get("scans", to: "scans#index")
      get("scans/texts", to: "scans#texts", as: :scan_texts)
      get("scans/terms", to: "scans#terms", as: :scan_terms)
      get("scans/candidates", to: "scans#candidates", as: :scan_candidates)
      post("scans/reread", to: "scans#reread", as: :scans_reread)
      post("scans/reopen", to: "scans#reopen", as: :scans_reopen)
      resource(:scan_key, only: %i[create destroy]) { post(:check) }
      resource(:scan_model, only: :create)
      resources(:newsletters, only: %i[index create edit update destroy]) do
        member do
          post(:sample)
          post(:deliver)
        end

        resources(:images, only: :create, controller: "newsletter_images")
      end

      resources(:changelog_releases, path: "changelog", except: :show) do
        get(:preview, on: :member)
      end

      post("impersonate/:user_id", to: "impersonations#create", as: :impersonate)
      delete("impersonate", to: "impersonations#destroy", as: :stop_impersonating)
    end

    get("profile", to: "profiles#show")
    patch("profile", to: "profiles#update")
    get("profile/display", to: "profiles#display", as: :profile_display)
    get("profile/fonts", to: "profiles#fonts", as: :profile_fonts)
    get("profile/level", to: "profiles#level", as: :profile_level)
    get("profile/backup", to: "profiles#backup", as: :profile_backup)
    get("profile/export", to: "profiles#export", as: :profile_export)
    post("profile/import", to: "profiles#import", as: :profile_import)
    post("profile/drive_backup", to: "profiles#drive_backup", as: :profile_drive_backup)
    post("profile/drive_restore", to: "profiles#drive_restore", as: :profile_drive_restore)
    delete("profile/reset", to: "profiles#reset", as: :profile_reset)
    delete("profile/account", to: "profiles#destroy", as: :profile_account)

    resource(:settings, only: %i[edit update destroy])
    patch("goal", to: "goals#update", as: :goal)
    post("reminders", to: "reminders#enable", as: :reminders_enable)

    get("desk", to: "desks#show", as: :desk)
    get("study", to: "study_sessions#show", as: :study)
    post("study/review", to: "study_sessions#review", as: :study_review)
    post("study/undo", to: "study_sessions#undo", as: :study_undo)
    get("search", to: "search#index", as: :search)
    get("mistakes", to: "mistakes#index", as: :mistakes)
    post("exercise_answers", to: "exercise_answers#create", as: :exercise_answers)
    get("progress", to: "progress#show", as: :progress)
    get("progress/history", to: "progress#history", as: :progress_history)
    get("progress/data", to: "progress#data", as: :progress_data)
    get("characters", to: "characters#index", as: :characters)
    get("characters/:text", to: "characters#show", as: :character, constraints: {text: %r{[^/]+}})
    get("characters/:text/words", to: "characters#words", as: :character_words, constraints: {text: %r{[^/]+}})
    get("dict", to: "dict#index", as: :dict)
    get("dict/:text", to: "dict#show", as: :dict_entry, constraints: {text: %r{[^/]+}})
    get("markup", to: "markup#show", as: :markup)
    get("markup/:id", to: "markup#show", as: :markup_sentence)
    patch("markup/:id", to: "markup#update")
    delete("markup/:id", to: "markup#destroy")

    get("sentences", to: "sentences#index", as: :sentences)
    get("sentences/:id", to: "sentences#show", as: :sentence, constraints: {id: /[0-9a-fA-F-]+/})
    get("chengyu", to: "chengyu#index", as: :chengyu)

    entry_redirect = to_localized.call { |params| "/dict/#{ERB::Util.url_encode(params[:text])}" }
    get("words", to: to_localized.call { "/dict" })
    get("collocations", to: to_localized.call { "/dict" })
    get("words/:text", to: entry_redirect, constraints: {text: %r{[^/]+}})
    get("collocations/:text", to: entry_redirect, constraints: {text: %r{[^/]+}})
    get("liangci", to: "liangci#index", as: :liangci)
    get("liangci/game", to: "liangci#game", as: :liangci_game)
    get("liangci/:text", to: "liangci#show", as: :liangci_entry, constraints: {text: %r{[^/]+}})
    get("measure-words", to: to_localized.call { "/liangci" })
    get("measure-words/game", to: to_localized.call { "/liangci/game" })
    get(
      "measure-words/:text",
      to: to_localized.call { |params| "/liangci/#{ERB::Util.url_encode(params[:text])}" },
      constraints: {text: %r{[^/]+}}
    )
    get("zhuci", to: "zhuci#index", as: :zhuci)
    get("zhuci/:text", to: "zhuci#show", as: :zhuci_entry, constraints: {text: %r{[^/]+}})
    get("particles", to: to_localized.call { "/zhuci" })
    get(
      "particles/:text",
      to: to_localized.call { |params| "/zhuci/#{ERB::Util.url_encode(params[:text])}" },
      constraints: {text: %r{[^/]+}}
    )
    get("everyday", to: "everyday#index", as: :everyday)
    post("everyday/age", to: "age_confirmations#create", as: :age_confirmation)
    get("phrases", to: "phrases#index", as: :phrases)
    get("phrases/:scene/dialogue", to: "phrases#dialogue", as: :phrase_dialogue, constraints: {scene: /[a-z_]+/})
    get("laws", to: "laws#index", as: :laws)
    get("laws/tokens", to: "laws#tokens", as: :laws_tokens, constraints: {format: "json"})
    get("laws/:topic", to: "laws#show", as: :law_topic, constraints: {topic: /[a-z]+/})
    get("notices", to: "notices#index", as: :notices)
    get("notices/:situation", to: "notices#show", as: :notices_situation, constraints: {situation: /[a-z]+/})
    get("naturalization", to: "naturalization#show", as: :naturalization)
    get("naturalization/tokens", to: "naturalization#tokens", as: :naturalization_tokens, constraints: {format: "json"})
    get("naturalization/test", to: "naturalization#test", as: :naturalization_test)
    get("naturalization/test/result", to: "naturalization#result", as: :naturalization_test_result)
    get(
      "naturalization/:bank(/:topic)",
      to: "naturalization#bank",
      as: :naturalization_bank,
      constraints: {bank: /written|oral/, topic: /[a-z]+/}
    )
    get("calendar", to: "calendar#show", as: :calendar)
    get("medicine", to: "medicine#show", as: :medicine)
    get("medicine/:section", to: "medicine#show", as: :medicine_section, constraints: {section: /[a-z]+/})
    get("medicine/:section/part", to: "medicine#part", as: :medicine_part, constraints: {section: /[a-z]+/})
    get("culture", to: "culture#index", as: :culture)
    get("games", to: "games#show", as: :games)
    get(
      "games/:game/:section",
      to: "games#show",
      as: :games_section,
      constraints: {game: /[a-z_]+/, section: /[a-z_]+/}
    )
    get(
      "games/:game/:section/part",
      to: "games#part",
      as: :games_part,
      constraints: {game: /[a-z_]+/, section: /[a-z_]+/}
    )
    get("variants", to: "variants#show", as: :variants)
    get("kanji", to: "kanji#show", as: :kanji)
    get("wenyan", to: "wenyan#index", as: :wenyan)
    get("wenyan/:id", to: "wenyan#show", as: :wenyan_lesson, constraints: {id: /[a-z-]+/})
    get("old-chinese", to: "old_chinese#index", as: :old_chinese)
    get("old-chinese/:id", to: "old_chinese#show", as: :old_chinese_lesson, constraints: {id: /[a-z-]+/})
    get("metro", to: "metro#show", as: :metro)
    get("metro/:city", to: "metro#show", as: :metro_city, constraints: {city: /[a-z]+/})
    get("metro/:city/part", to: "metro#part", as: :metro_part, constraints: {city: /[a-z]+/})
    get("calendar/festivals", to: "festivals#index", as: :festivals)
    get("map", to: "map#show", as: :map)
    get("map/card", to: "map#card", as: :map_card)
    get("map/search", to: "map#search", as: :map_search)
    get("radicals", to: "radicals#index", as: :radicals)
    get("radicals/:text", to: "radicals#show", as: :radical, constraints: {text: %r{[^/]+}})
    get("handwriting", to: "handwriting#show", as: :handwriting)
    get("writing", to: "writing#show", as: :writing)
    post("writing/grade", to: "writing#grade", as: :writing_grade)
    get("copybook", to: "copybook#show", as: :copybook)
    get("copybook/sheet", to: "copybook_sheets#show", as: :copybook_sheet)
    get("calligraphy", to: "calligraphy#show", as: :calligraphy)
    get(
      "calligraphy/scripts/:script",
      to: "calligraphy#script",
      as: :calligraphy_script,
      constraints: {script: /regular|clerical|seal|running|cursive/}
    )
    get("calligraphy/tools", to: "calligraphy#tools", as: :calligraphy_tools)
    get("calligraphy/brush", to: "calligraphy#brush", as: :calligraphy_brush)
    get("calligraphy/hand", to: "calligraphy#hand", as: :calligraphy_hand)
    get("calligraphy/strokes", to: "calligraphy#strokes", as: :calligraphy_strokes)
    get("calligraphy/structure", to: "calligraphy#structure", as: :calligraphy_structure)
    get("calligraphy/scripts", to: "calligraphy#scripts", as: :calligraphy_scripts)
    get("calligraphy/works", to: "calligraphy#works", as: :calligraphy_works)
    get("calligraphy/videos", to: "calligraphy#videos", as: :calligraphy_videos)
    get("calligraphy/check", to: "calligraphy#check", as: :calligraphy_check)
    get("calligraphy/words", to: "calligraphy#words", as: :calligraphy_words)
    get("calligraphy/taiwan", to: "calligraphy#taiwan", as: :calligraphy_taiwan)
    get("plan", to: "study_plans#show", as: :study_plan)
    get("plan/new", to: "study_plans#new", as: :new_study_plan)
    post("plan", to: "study_plans#create")
    get("practice", to: "practice#index", as: :practice)
    get("practice/pinyin", to: "practice#pinyin", as: :practice_pinyin)
    get("practice/zhuyin", to: "practice#zhuyin", as: :practice_zhuyin)
    get("practice/drill", to: "practice#drill", as: :practice_drill)
    post("practice/drill", to: "practice#drill_result", as: :practice_drill_result)
    get("practice/progress", to: "practice#progress", as: :practice_progress)
    get("practice/zhuyin-trainer", to: "zhuyin_trainings#show", as: :zhuyin_training)
    post("practice/zhuyin-trainer", to: "zhuyin_trainings#update")
    get("practice/numbers", to: "numbers#show", as: :practice_numbers)
    post("practice/numbers", to: "numbers#result", as: :practice_numbers_result)
    get("practice/typing", to: "practice#typing", as: :practice_typing)
    post("practice/typing", to: "practice#typing_result", as: :practice_typing_result)
    get("practice/dictation", to: "dictations#show", as: :practice_dictation)
    post("practice/dictation", to: "dictations#create")
    get("practice/listening", to: "listening_drills#show", as: :practice_listening)
    post("practice/listening", to: "listening_drills#create")
    get("practice/characters", to: "character_parts#show", as: :practice_characters)
    post("practice/characters", to: "character_parts#create")
    get("syllables", to: "syllables#show", as: :syllables)
    get("names", to: "names#show", as: :names)
    get("names/data", to: "names#data", as: :names_data, defaults: {format: :json})
    get("hanzi", to: "hanzi#show", as: :hanzi)
    get("cangjie", to: "cangjie#show", as: :cangjie)
    get("cangjie/lessons", to: "cangjie_lessons#index", as: :cangjie_lessons)
    get("cangjie/lessons/:id", to: "cangjie_lessons#show", as: :cangjie_lesson)
    get("pronunciation", to: "pronunciation#show", as: :pronunciation)
    get("pronunciation/judge", to: "pronunciation_judgments#index", as: :pronunciation_judgments)
    get(
      "pronunciation/judge/:id/audio",
      to: "pronunciation_judgments#audio",
      as: :pronunciation_judgment_audio,
      constraints: {id: /\d+/}
    )
    patch(
      "pronunciation/judge/:id",
      to: "pronunciation_judgments#update",
      as: :pronunciation_judgment,
      constraints: {id: /\d+/}
    )
    delete("pronunciation/judge/:id", to: "pronunciation_judgments#destroy", constraints: {id: /\d+/})
    get("pronunciation/warmup", to: "warmups#show", as: :pronunciation_warmup)
    post("pronunciation/warmup", to: "warmups#create", defaults: {format: :json})
    delete("pronunciation/warmup", to: "warmups#destroy")
    get("graded", to: "graded#index", as: :graded)
    get(
      "graded/:level",
      to: "graded#series",
      as: :graded_series,
      constraints: {level: Regexp.union(Graded::Library::SERIES)}
    )
    get("graded/:level", to: "graded#index", as: :graded_level)
    get("graded/:level/:id", to: "graded#show", as: :graded_text)
    post("graded/:level/:id/done", to: "graded#complete", as: :graded_text_done)
    post("graded/:level/:id/words", to: "graded#words", as: :graded_text_words)
    get("grammar", to: "grammar#index", as: :grammar)
    get("grammar/:id", to: "grammar#show", as: :grammar_lesson)
    get("pairs", to: "word_pairs#index", as: :word_pairs)
    get("pairs/:id", to: "word_pairs#show", as: :word_pair, constraints: {id: /[a-z-]+/})
    get("tocfl", to: "tocfl#index", as: :tocfl_levels)
    get("tocfl/exam", to: "tocfl#exam", as: :tocfl_exam)
    get("tocfl/:id", to: "tocfl#show", as: :tocfl_level)
    get("tbcl", to: "tbcl#index", as: :tbcl_levels)
    get("tbcl/:id", to: "tbcl#show", as: :tbcl_level, constraints: {id: /[1-7]/})
    get("tbcl/:id/characters", to: "character_sheets#show", as: :tbcl_characters, constraints: {id: /[1-7]/})
    get(
      "tbcl/:id/characters/rows/:part",
      to: "character_sheets#rows",
      as: :tbcl_character_rows,
      constraints: {id: /[1-7]/, part: /[1-9]\d?/}
    )
    scope("downloads", controller: :downloads, as: :download) do
      get("characters/:level/:readings", action: :characters, as: :characters, constraints: {level: /[1-7]/})
      get("tbcl/:level", action: :tbcl, as: :tbcl, constraints: {level: /[1-7]/})
      get("tocfl/:id", action: :tocfl, as: :tocfl, constraints: {id: /\d+/})
      get("calligraphy/:id/:number", action: :calligraphy, as: :calligraphy, constraints: {number: /[1-9]\d?/})
      post("print", action: :print, as: :print)
    end

    get("desks", to: "collections#index", as: :desks)
    get("desks/new", to: "collections#new", as: :new_desk)
    post("desks/song", to: "collections#song", as: :desk_song)
    post("desks/preview", to: "collections#preview", as: :desk_preview)
    post("desks/import", to: "deck_imports#preview", as: :desk_import_preview)
    post("desks/import/deck", to: "deck_imports#create", as: :desk_import)
    post("desks/known", to: "collections#mark_known", as: :desk_mark_known)
    post("desks/reorder", to: "collections#reorder", as: :reorder_desks)
    post("desks", to: "collections#create")
    get("desks/:id", to: "collections#show", as: :my_desk)
    patch("desks/:id", to: "collections#update")
    delete("desks/:id", to: "collections#destroy")
    post("desks/:id/items", to: "collections#add_item", as: :my_desk_items)
    post("desks/:id/cards", to: "collections#add_cards", as: :my_desk_cards)
    delete("desks/:id/items", to: "collections#remove_items", as: :my_desk_bulk_items)
    delete(
      "desks/:id/items/:lexeme_id",
      to: "collections#remove_item",
      as: :my_desk_item,
      constraints: {lexeme_id: /\d+/}
    )
    post("quick_add", to: "quick_adds#create", as: :quick_add)
    delete("quick_add", to: "quick_adds#destroy")
    get("quick_add/:lexeme_id", to: "quick_adds#show", as: :quick_add_sheet, constraints: {lexeme_id: /\d+/})

    post("groups/reorder", to: "collection_groups#reorder", as: :reorder_groups)
    post("groups", to: "collection_groups#create", as: :groups)
    get("groups/:id", to: "collection_groups#show", as: :group)
    patch("groups/:id", to: "collection_groups#update")
    delete("groups/:id", to: "collection_groups#destroy")
    post("groups/:id/decks", to: "collection_groups#add_deck", as: :group_decks)
    post("groups/:id/reorder", to: "collection_groups#reorder_decks", as: :reorder_group_decks)
    delete(
      "groups/:id/decks/:deck_id",
      to: "collection_groups#remove_deck",
      as: :group_deck,
      constraints: {deck_id: /\d+/}
    )

    get("shares", to: "deck_shares#index", as: :deck_shares)
    post("desks/:deck_id/share", to: "deck_shares#create", as: :share_desk, constraints: {deck_id: /\d+/})
    post("groups/:group_id/share", to: "deck_shares#create", as: :share_group, constraints: {group_id: /\d+/})
    get("s/:token", to: "deck_shares#show", as: :deck_share)
    post("s/:token", to: "deck_shares#accept", as: :accept_deck_share)
    delete("shares/:token", to: "deck_shares#destroy", as: :revoke_deck_share)

    get("reader", to: "reader#index", as: :reader)
    get("reader/new", to: "reader#new", as: :new_reader_text)
    get("scan", to: "scans#new", as: :new_scan)
    post("reader", to: "reader#create")
    post("reader/activate", to: "reader#activate", as: :reader_activate)
    get("reader/:id", to: "reader#show", as: :reader_text)
    delete("reader/:id", to: "reader#destroy")
    post("reader/:id/desk", to: "reader#create_desk", as: :reader_text_desk)

    get("lookup", to: "doors#lookup", as: :lookup)
    scope("doors") do
      get("words", to: "doors#words", as: :words_door)
      get("text", to: "doors#text", as: :text_door)
      get(
        ":door/continue",
        to: "doors#continue",
        as: :door_continue,
        constraints: {door: Regexp.union(Onboarding::Entry::DOORS)}
      )
      post(":door", to: "doors#create", as: :door_handover)
    end

    get("stories", to: "stories#index", as: :stories)
    get("stories/:id", to: "stories#show", as: :story, constraints: {id: /\d+/})

    scope("exams", constraints: {slug: /[a-z0-9-]+/}) do
      get("", to: "exams#index", as: :exams)
      get("speaking", to: "exam_speaking#show", as: :exam_speaking)
      get(":slug", to: "exams#show", as: :exam)
      post(":slug/result", to: "exams#record", as: :exam_result, defaults: {format: :json})
    end

    scope("starter", constraints: {slug: /[a-z0-9-]+/}) do
      post("skip", to: "starter_lessons#skip", as: :starter_skip)
      delete("skip", to: "starter_lessons#restore")
      get(":slug", to: "starter_lessons#show", as: :starter_lesson)
      post(":slug", to: "starter_lessons#complete")
      get(":slug/done", to: "starter_lessons#done", as: :starter_lesson_done)
    end

    scope("course", constraints: {slug: /[a-z0-9-]+/, stage: /[a-z0-9]+/}) do
      get("", to: "course#index", as: :course)
      get("stages/:stage", to: "course#index", as: :course_stage)
      get("stages/:stage/part", to: "course#stage", as: :course_stage_part)
      get("progress", to: "course#progress_report", as: :course_progress)
      get("exam/:stage", to: "course#exam", as: :course_exam)
      post("exam/:stage", to: "course#complete_exam", as: :course_exam_done)
      get(":slug", to: "course#show", as: :course_lesson)
      post(":slug/place", to: "course#place", as: :course_lesson_place)
      post(":slug/deck", to: "course#deck", as: :course_lesson_deck)
      post(":slug/feedback", to: "course#feedback", as: :course_lesson_feedback)
    end

    get("start", to: "onboarding#show", as: :onboarding_start)
    post("start", to: "onboarding#create")

    get("tones", to: "tones#show", as: :tones)
    get("tones/drill", to: "tones#drill", as: :tones_drill)

    get("triage", to: "triage#show", as: :triage)
    post("triage", to: "triage#create")

    get("placement", to: "placement_tests#show", as: :placement)
    post("placement", to: "placement_tests#create")
    post("placement/answer", to: "placement_tests#answer", as: :placement_answer)
    post("placement/apply", to: "placement_tests#apply", as: :placement_apply)

    scope("textbook", constraints: {book: /\d+/, lesson: /\d+/}) do
      get("", to: "textbook#index", as: :textbook)
      get("phrases", to: "phrase_drills#index", as: :textbook_phrases)
      post(":book/:lesson/known", to: "textbook#mark_known", as: :textbook_lesson_known)
      post(":book/:lesson/deck", to: "textbook#deck", as: :textbook_lesson_deck)
      get(":book/:lesson", to: "textbook#show", as: :textbook_lesson)
    end

    get("zh-TW", to: to_localized.call { "/desk" })
    get(
      "zh-TW/*rest",
      to: to_localized.call { |params|
        "/#{params[:rest].split("/").map { |part| ERB::Util.url_encode(part) }.join("/")}"
      }
    )
  end
end
