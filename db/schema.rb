# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2027_01_01_074537) do
  # These are extensions that must be enabled in order to support this database
  enable_extension("pg_catalog.plpgsql")
  enable_extension("pg_trgm")
  enable_extension("pgcrypto")

  create_table("activity_events", force: :cascade) do |t|
    t.string("action", null: false)
    t.string("controller", null: false)
    t.datetime("created_at", null: false)
    t.string("path", null: false)
    t.bigint("user_id")
    t.string("verb", null: false)
    t.jsonb("details")
    t.index(["created_at"], name: "index_activity_events_on_created_at")
    t.index(["user_id", "created_at"], name: "index_activity_events_on_user_id_and_created_at")
  end

  create_table("changelog_releases", force: :cascade) do |t|
    t.string("version", null: false)
    t.date("released_on", null: false)
    t.string("status", default: "draft", null: false)
    t.datetime("published_at")
    t.boolean("announce", default: true, null: false)
    t.jsonb("texts", default: {}, null: false)
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["version"], name: "index_changelog_releases_on_version", unique: true)
    t.check_constraint(
      "(status::text = 'published'::text) = (published_at IS NOT NULL)",
      name: "changelog_releases_published_at"
    )
    t.check_constraint(
      "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying]::text[])",
      name: "changelog_releases_status"
    )
  end

  create_table("china_markers", force: :cascade) do |t|
    t.boolean("active", default: true, null: false)
    t.datetime("created_at", null: false)
    t.integer("china_hits", default: 0, null: false)
    t.text("note")
    t.string("taiwan_form")
    t.integer("taiwan_hits", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.string("word", null: false)
    t.integer("band", default: 0, null: false)
    t.index(["active"], name: "index_china_markers_on_active")
    t.index(["band", "active"], name: "index_china_markers_on_band_and_active")
    t.index(["word"], name: "index_china_markers_on_word", unique: true)
  end

  create_table("collection_group_items", primary_key: ["collection_group_id", "collection_id"], force: :cascade) do |t|
    t.bigint("collection_group_id", null: false)
    t.bigint("collection_id", null: false)
    t.integer("position", default: 0, null: false)
    t.index(
      ["collection_group_id", "position"],
      name: "index_collection_group_items_on_group_and_position",
      include: ["collection_id"]
    )
    t.index(["collection_id", "collection_group_id"], name: "index_collection_group_items_on_collection_id")
  end

  create_table("collection_groups", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.string("name", null: false)
    t.integer("position", default: 0, null: false)
    t.integer("collections_count", default: 0, null: false)
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["user_id", "name"], name: "index_collection_groups_on_user_name", unique: true)
    t.index(["user_id", "position", "id"], name: "index_collection_groups_on_user_position")
  end

  create_table("collection_items", primary_key: ["collection_id", "lexeme_id"], force: :cascade) do |t|
    t.bigint("collection_id", null: false)
    t.bigint("lexeme_id", null: false)
    t.integer("position", default: 0, null: false)
    t.index(["lexeme_id"], name: "index_collection_items_on_lexeme_id")
  end

  create_table("collections", force: :cascade) do |t|
    t.datetime("created_at", null: false)
    t.text("description")
    t.integer("items_count", default: 0, null: false)
    t.integer("kind", default: 0, null: false)
    t.datetime("last_used_at")
    t.string("level_tag")
    t.string("name", null: false)
    t.integer("position", default: 0, null: false)
    t.jsonb("settings", default: {}, null: false)
    t.datetime("updated_at", null: false)
    t.bigint("user_id")
    t.index(["name"], name: "index_collections_on_name_system", unique: true, where: "(user_id IS NULL)")
    t.index(["user_id", "name"], name: "index_collections_on_user_name", unique: true, where: "(user_id IS NOT NULL)")
    t.index(
      ["user_id", "position", "id"],
      name: "index_collections_on_user_position",
      where: "((user_id IS NOT NULL) AND (kind = 0))"
    )
  end

  create_table("content_sources", force: :cascade) do |t|
    t.text("attribution")
    t.integer("audio_count", default: 0, null: false)
    t.integer("collocations_count", default: 0, null: false)
    t.datetime("created_at", null: false)
    t.boolean("enabled", default: true, null: false)
    t.boolean("enabled_for_admins", default: true, null: false)
    t.boolean("license_commercial", default: false, null: false)
    t.boolean("license_derivatives", default: false, null: false)
    t.string("license_name")
    t.string("license_url")
    t.string("name", null: false)
    t.string("name_en")
    t.text("notes")
    t.integer("register")
    t.integer("sentences_count", default: 0, null: false)
    t.string("slug", null: false)
    t.boolean("statistics_only", default: false, null: false)
    t.boolean("style_sample", default: true, null: false)
    t.integer("translations_count", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.string("url")
    t.integer("medium")
    t.integer("production")
    t.integer("formality")
    t.integer("purpose")
    t.index(["enabled"], name: "index_content_sources_on_enabled")
    t.index(["production"], name: "index_content_sources_on_production")
    t.index(["slug"], name: "index_content_sources_on_slug", unique: true)
  end

  create_table("course_completions", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.string("slug", null: false)
    t.integer("score", default: 0, null: false)
    t.integer("total", default: 0, null: false)
    t.datetime("completed_at")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.jsonb("answers", default: {}, null: false)
    t.string("tab")
    t.index(["user_id", "slug"], name: "index_course_completions_on_user_and_slug", unique: true)
  end

  create_table("course_feedbacks", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.string("slug", null: false)
    t.integer("rating", limit: 2)
    t.text("report")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["updated_at"], name: "index_course_feedbacks_on_updated_at")
    t.index(["user_id", "slug"], name: "index_course_feedbacks_on_user_id_and_slug", unique: true)
  end

  create_table("deck_share_acceptances", force: :cascade) do |t|
    t.bigint("deck_share_id", null: false)
    t.bigint("user_id", null: false)
    t.bigint("collection_id")
    t.bigint("collection_group_id")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(
      ["collection_group_id"],
      name: "index_deck_share_acceptances_on_collection_group_id",
      where: "(collection_group_id IS NOT NULL)"
    )
    t.index(
      ["collection_id"],
      name: "index_deck_share_acceptances_on_collection_id",
      where: "(collection_id IS NOT NULL)"
    )
    t.index(
      ["deck_share_id", "user_id"],
      name: "index_deck_share_acceptances_on_deck_share_id_and_user_id",
      unique: true
    )
    t.index(["user_id"], name: "index_deck_share_acceptances_on_user_id")
  end

  create_table("deck_shares", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.string("token", null: false)
    t.integer("kind", default: 0, null: false)
    t.string("name", null: false)
    t.integer("decks_count", default: 1, null: false)
    t.integer("cards_count", default: 0, null: false)
    t.integer("accepted_count", default: 0, null: false)
    t.jsonb("payload", default: {}, null: false)
    t.datetime("expires_at")
    t.datetime("revoked_at")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.bigint("collection_id")
    t.bigint("collection_group_id")
    t.index(
      ["collection_group_id"],
      name: "index_deck_shares_on_live_collection_group",
      unique: true,
      where: "(revoked_at IS NULL)"
    )
    t.index(
      ["collection_id"],
      name: "index_deck_shares_on_live_collection",
      unique: true,
      where: "(revoked_at IS NULL)"
    )
    t.index(["token"], name: "index_deck_shares_on_token", unique: true)
    t.index(["user_id", "created_at"], name: "index_deck_shares_on_user_id_and_created_at")
  end

  create_table("exercise_answers", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.integer("source", null: false)
    t.string("slug", null: false)
    t.string("task", null: false)
    t.boolean("correct", default: false, null: false)
    t.datetime("answered_at", null: false)
    t.index(
      ["user_id", "source", "slug", "task"],
      name: "index_exercise_answers_on_user_id_and_source_and_slug_and_task",
      unique: true
    )
  end

  create_table("graded_completions", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.string("text_id", null: false)
    t.integer("score")
    t.integer("total")
    t.datetime("completed_at", null: false)
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["user_id", "text_id"], name: "index_graded_completions_on_user_id_and_text_id", unique: true)
  end

  create_table("lexeme_content_sources", force: :cascade) do |t|
    t.bigint("content_source_id", null: false)
    t.datetime("created_at", null: false)
    t.bigint("lexeme_id", null: false)
    t.index(["content_source_id"], name: "index_lexeme_content_sources_on_content_source_id")
    t.index(["lexeme_id", "content_source_id"], name: "index_lexeme_sources_unique", unique: true)
  end

  create_table("lexeme_links", force: :cascade) do |t|
    t.bigint("child_id", null: false)
    t.bigint("parent_id", null: false)
    t.integer("position", default: 0, null: false)
    t.string("reading")
    t.index(["child_id", "reading"], name: "index_lexeme_links_on_child_id_and_reading")
    t.index(
      ["parent_id", "child_id", "position"],
      name: "index_lexeme_links_on_parent_id_and_child_id_and_position",
      unique: true
    )
    t.index(["parent_id", "position"], name: "index_lexeme_links_on_parent_id_and_position")
  end

  create_table("lexeme_memories", force: :cascade) do |t|
    t.datetime("activated_at")
    t.datetime("created_at", null: false)
    t.float("difficulty")
    t.datetime("due_at")
    t.integer("facet", default: 0, null: false)
    t.integer("lapses", default: 0, null: false)
    t.datetime("last_reviewed_at")
    t.bigint("lexeme_id", null: false)
    t.integer("reps", default: 0, null: false)
    t.float("stability")
    t.integer("state", default: 0, null: false)
    t.integer("step", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.bigint("user_id")
    t.float("slow_stability")
    t.float("fast_stability")
    t.index(
      ["lexeme_id", "facet", "user_id"],
      name: "index_lexeme_memories_on_lexeme_id_and_facet_and_user_id",
      unique: true
    )
    t.index(
      ["user_id", "due_at"],
      name: "index_lexeme_memories_due",
      where: "((activated_at IS NOT NULL) AND (state <> 0))"
    )
    t.index(
      ["user_id", "state", "lexeme_id"],
      name: "index_lexeme_memories_activated",
      where: "(activated_at IS NOT NULL)"
    )
    t.index(["user_id"], name: "index_lexeme_memories_on_user_id")
  end

  create_table("lexeme_reviews", force: :cascade) do |t|
    t.float("difficulty_after")
    t.float("difficulty_before")
    t.datetime("due_after")
    t.float("elapsed_days")
    t.integer("elapsed_ms")
    t.integer("facet", default: 0, null: false)
    t.bigint("lexeme_id", null: false)
    t.bigint("lexeme_memory_id", null: false)
    t.integer("rating", null: false)
    t.datetime("reviewed_at", null: false)
    t.float("scheduled_days")
    t.uuid("session_id")
    t.float("stability_after")
    t.float("stability_before")
    t.integer("state_before")
    t.bigint("user_id")
    t.date("reviewed_on", null: false)
    t.index(["lexeme_id", "reviewed_at"], name: "index_lexeme_reviews_on_lexeme_id_and_reviewed_at")
    t.index(["lexeme_memory_id"], name: "index_lexeme_reviews_on_lexeme_memory_id")
    t.index(["reviewed_on", "user_id"], name: "index_lexeme_reviews_on_reviewed_on_and_user_id")
    t.index(["session_id"], name: "index_lexeme_reviews_on_session_id")
    t.index(["user_id", "reviewed_at"], name: "index_lexeme_reviews_on_user_id_and_reviewed_at")
  end

  create_table("lexeme_senses", force: :cascade) do |t|
    t.bigint("content_source_id")
    t.datetime("created_at", null: false)
    t.jsonb("data", default: {}, null: false)
    t.text("gloss_zh")
    t.bigint("lexeme_id", null: false)
    t.jsonb("meanings", default: {}, null: false)
    t.string("pos")
    t.integer("position", default: 0, null: false)
    t.string("reading")
    t.string("register")
    t.datetime("updated_at", null: false)
    t.index(["content_source_id"], name: "index_lexeme_senses_on_content_source_id")
    t.index(["lexeme_id", "position"], name: "index_lexeme_senses_on_lexeme_id_and_position", unique: true)
  end

  create_table("lexemes", force: :cascade) do |t|
    t.string("audio_url")
    t.datetime("created_at", null: false)
    t.jsonb("data", default: {}, null: false)
    t.virtual(
      "freq_rank",
      type: :integer,
      as: "\nCASE\n    WHEN ((data ->> 'freq_rank'::text) ~ '^-?[0-9]+$'::text) THEN ((data ->> 'freq_rank'::text))::integer\n    ELSE NULL::integer\nEND",
      stored: true
    )
    t.integer("kind", null: false)
    t.virtual(
      "level_index",
      type: :integer,
      as: "COALESCE(\nCASE (data ->> 'tocfl_level'::text)\n    WHEN 'Novice1'::text THEN 1\n    WHEN 'Novice2'::text THEN 2\n    WHEN 'A1'::text THEN 3\n    WHEN 'A2'::text THEN 4\n    WHEN 'B1'::text THEN 5\n    WHEN 'B2'::text THEN 6\n    WHEN 'C'::text THEN 7\n    ELSE NULL::integer\nEND,\nCASE\n    WHEN (kind = 7) THEN\n    CASE\n        WHEN ((data ->> 'tbcl_grade'::text) ~ '^-?[0-9]+$'::text) THEN ((data ->> 'tbcl_grade'::text))::integer\n        ELSE NULL::integer\n    END\n    ELSE\n    CASE (data ->> 'tbcl_grade'::text)\n        WHEN '1'::text THEN 2\n        WHEN '2'::text THEN 3\n        WHEN '3'::text THEN 4\n        WHEN '4'::text THEN 5\n        WHEN '5'::text THEN 6\n        WHEN '6'::text THEN 7\n        WHEN '7'::text THEN 7\n        ELSE NULL::integer\n    END\nEND)",
      stored: true
    )
    t.jsonb("meanings", default: {}, null: false)
    t.virtual(
      "moe_index",
      type: :integer,
      as: "\nCASE\n    WHEN ((data ->> 'moe_index'::text) ~ '^-?[0-9]+$'::text) THEN ((data ->> 'moe_index'::text))::integer\n    ELSE NULL::integer\nEND",
      stored: true
    )
    t.uuid("public_id")
    t.jsonb("readings", default: {}, null: false)
    t.boolean("restricted", default: false, null: false)
    t.float("score")
    t.text("search_text")
    t.jsonb("sources", default: [], null: false)
    t.virtual(
      "tbcl_grade",
      type: :integer,
      as: "\nCASE\n    WHEN ((data ->> 'tbcl_grade'::text) ~ '^[0-9]+$'::text) THEN ((data ->> 'tbcl_grade'::text))::integer\n    ELSE NULL::integer\nEND",
      stored: true
    )
    t.string("text", null: false)
    t.integer("tier", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.index(
      "(((data ->> 'radical_number'::text))::integer)",
      name: "index_lexemes_on_radical_number",
      where: "((kind = 0) AND ((data ->> 'radical_number'::text) ~ '^[0-9]+$'::text))"
    )
    t.index("((data ->> 'radical'::text))", name: "index_lexemes_on_radical", where: "(kind = 0)")
    t.index(
      "kind, ((data ->> 'chengyu_tone'::text)), ((data ->> 'chengyu_kind'::text)), ((data ->> 'tbcl_grade'::text))",
      name: "index_lexemes_chengyu_facets",
      where: "((data ->> 'chengyu'::text) = 'true'::text)"
    )
    t.index(
      "string_to_array(search_text, ' '::text)",
      name: "index_lexemes_on_search_tokens",
      where: "((kind <> 4) AND (search_text IS NOT NULL))",
      using: :gin
    )
    t.index(
      ["freq_rank", "id"],
      name: "index_lexemes_on_everyday_taiwan",
      where: "(((data ->> 'taiwan_only'::text) = 'true'::text) AND ((data ->> 'tier'::text) = '1'::text))"
    )
    t.index(
      ["id"],
      name: "index_lexemes_on_china_side",
      where: "(COALESCE(((data -> 'page'::text) ->> 'china_everyday'::text), (data ->> 'china_everyday'::text)) = 'false'::text)"
    )
    t.index(
      ["id"],
      name: "index_lexemes_on_unprompted_pages",
      where: "((sources ?| ARRAY['Taiwan everyday'::text, 'Taiwan medicine'::text, 'Taiwan games'::text, 'Taiwan places'::text]) AND (NOT (data ? 'page'::text)) AND (((data ->> 'domain'::text) = 'intimacy'::text) OR ((data -> 'placements'::text) @> '[{\"domain\": \"intimacy\"}]'::jsonb) OR ((data ->> 'register'::text) = 'vulgar'::text) OR ((data ->> 'insult'::text) = 'true'::text)))"
    )
    t.index(
      ["id"],
      name: "index_lexemes_on_voiced_sentences",
      where: "((kind = 4) AND (NOT restricted) AND (data ? 'audio'::text))"
    )
    t.index(["kind", "freq_rank", "moe_index", "text"], name: "index_lexemes_frequency_order")
    t.index(["kind", "tbcl_grade"], name: "index_lexemes_on_kind_and_tbcl_grade")
    t.index(["kind", "text"], name: "index_lexemes_on_kind_and_text", unique: true)
    t.index(
      ["level_index", "freq_rank", "moe_index", "text"],
      name: "index_lexemes_chengyu_order",
      where: "((data ->> 'chengyu'::text) = 'true'::text)"
    )
    t.index(
      ["level_index", "freq_rank", "moe_index", "text"],
      name: "index_lexemes_curriculum_order",
      where: "(kind = ANY (ARRAY[0, 1]))"
    )
    t.index(["public_id"], name: "index_lexemes_on_public_id", unique: true, where: "(public_id IS NOT NULL)")
    t.index(["restricted"], name: "index_lexemes_on_restricted", where: "restricted")
    t.index(["score"], name: "index_lexemes_on_score")
    t.index(
      ["search_text"],
      name: "index_lexemes_on_search_text",
      opclass: :gin_trgm_ops,
      where: "((kind <> 4) AND (search_text IS NOT NULL))",
      using: :gin
    )
    t.index(["sources"], name: "index_lexemes_on_sources", using: :gin)
    t.index(["text"], name: "index_lexemes_on_text", opclass: :gin_trgm_ops, where: "(kind <> 4)", using: :gin)
    t.index(["tier", "kind"], name: "index_lexemes_on_tier_and_kind")
  end

  create_table("mail_events", force: :cascade) do |t|
    t.bigint("user_id")
    t.string("email")
    t.string("list", null: false)
    t.string("event", null: false)
    t.string("letter", default: "", null: false)
    t.string("source", default: "", null: false)
    t.string("detail", default: "", null: false)
    t.integer("count")
    t.text("summary", default: "", null: false)
    t.datetime("created_at", null: false)
    t.index(["created_at"], name: "index_mail_events_on_created_at")
    t.index(["user_id", "created_at"], name: "index_mail_events_on_user_id_and_created_at")
  end

  create_table("mail_links", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.string("token_digest", null: false)
    t.string("kind", null: false)
    t.string("list", null: false)
    t.string("letter", default: "", null: false)
    t.string("target", default: "", null: false)
    t.string("delivery_type")
    t.bigint("delivery_id")
    t.integer("clicks_count", default: 0, null: false)
    t.datetime("used_at")
    t.datetime("created_at", null: false)
    t.index(["delivery_type", "delivery_id"], name: "index_mail_links_on_delivery_type_and_delivery_id")
    t.index(["token_digest"], name: "index_mail_links_on_token_digest", unique: true)
    t.index(["user_id"], name: "index_mail_links_on_user_id")
  end

  create_table("newsletter_deliveries", force: :cascade) do |t|
    t.bigint("newsletter_id", null: false)
    t.bigint("user_id", null: false)
    t.string("locale", null: false)
    t.datetime("sent_at")
    t.string("error")
    t.datetime("clicked_at")
    t.integer("clicks_count", default: 0, null: false)
    t.datetime("unsubscribed_at")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["newsletter_id", "user_id"], name: "index_newsletter_deliveries_on_newsletter_and_user", unique: true)
    t.index(["sent_at"], name: "index_newsletter_deliveries_on_sent_at")
    t.index(["user_id"], name: "index_newsletter_deliveries_on_user_id")
  end

  create_table("newsletter_images", force: :cascade) do |t|
    t.bigint("newsletter_id", null: false)
    t.string("content_type", null: false)
    t.string("filename", null: false)
    t.binary("data", null: false)
    t.integer("byte_size", null: false)
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["newsletter_id"], name: "index_newsletter_images_on_newsletter_id")
  end

  create_table("newsletters", force: :cascade) do |t|
    t.string("subject_en", default: "", null: false)
    t.string("subject_ru", default: "", null: false)
    t.string("preheader_en", default: "", null: false)
    t.string("preheader_ru", default: "", null: false)
    t.text("body_en", default: "", null: false)
    t.text("body_ru", default: "", null: false)
    t.jsonb("buttons", default: [], null: false)
    t.datetime("sent_at")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.jsonb("audience", default: {}, null: false)
    t.string("subject_vi", default: "", null: false)
    t.string("preheader_vi", default: "", null: false)
    t.text("body_vi", default: "", null: false)
    t.string("subject_de", default: "", null: false)
    t.string("preheader_de", default: "", null: false)
    t.text("body_de", default: "", null: false)
    t.string("subject_ind", default: "", null: false)
    t.string("preheader_ind", default: "", null: false)
    t.text("body_ind", default: "", null: false)
    t.string("subject_ja", default: "", null: false)
    t.string("preheader_ja", default: "", null: false)
    t.text("body_ja", default: "", null: false)
  end

  create_table("page_views", force: :cascade) do |t|
    t.date("day", null: false)
    t.string("path", null: false)
    t.string("locale", default: "", null: false)
    t.string("source", default: "", null: false)
    t.string("device", default: "", null: false)
    t.string("country", default: "", null: false)
    t.integer("views", default: 0, null: false)
    t.boolean("signed_in", default: false, null: false)
    t.string("via", default: "", null: false)
    t.index(
      ["day", "path", "locale", "source", "device", "country", "signed_in", "via"],
      name: "index_page_views_on_dimensions",
      unique: true
    )
  end

  create_table("placement_tests", force: :cascade) do |t|
    t.jsonb("asked", default: [], null: false)
    t.datetime("created_at", null: false)
    t.integer("current_grade")
    t.jsonb("intake", default: {}, null: false)
    t.jsonb("pending", default: {}, null: false)
    t.jsonb("profile", default: {}, null: false)
    t.integer("result_grade")
    t.integer("seeded_count", default: 0, null: false)
    t.integer("status", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.bigint("user_id")
    t.index(["user_id"], name: "index_placement_tests_on_user_id")
  end

  create_table("places", force: :cascade) do |t|
    t.string("text", null: false)
    t.string("kind", null: false)
    t.string("county")
    t.string("township")
    t.string("trust", null: false)
    t.string("pinyin")
    t.string("zhuyin")
    t.string("name_en")
    t.float("latitude", limit: 24)
    t.float("longitude", limit: 24)
    t.index(["text", "trust"], name: "index_places_on_text_and_trust", opclass: {text: :varchar_pattern_ops})
  end

  create_table("pronunciation_attempts", force: :cascade) do |t|
    t.string("best_match")
    t.datetime("created_at", null: false)
    t.string("level")
    t.bigint("lexeme_id", null: false)
    t.boolean("ok", default: false, null: false)
    t.string("recognized")
    t.boolean("rejected", default: false, null: false)
    t.integer("score_final")
    t.integer("score_initial")
    t.integer("score_medial")
    t.integer("score_overall")
    t.integer("score_syllable")
    t.integer("score_tone")
    t.integer("syllable_index", default: 0, null: false)
    t.string("syllable_key")
    t.bigint("user_id")
    t.index(["lexeme_id"], name: "index_pronunciation_attempts_on_lexeme_id")
    t.index(["user_id", "created_at"], name: "index_pronunciation_attempts_on_user_id_and_created_at")
    t.index(["user_id", "syllable_key", "created_at"], name: "idx_attempts_user_syllable_time")
  end

  create_table("pronunciation_recordings", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.bigint("lexeme_id")
    t.string("text", null: false)
    t.string("syllable_keys", default: [], null: false, array: true)
    t.jsonb("syllables", default: [], null: false)
    t.jsonb("expected", default: [], null: false)
    t.binary("audio", null: false)
    t.string("content_type")
    t.integer("verdict", default: 0, null: false)
    t.integer("rejected_indices", default: [], null: false, array: true)
    t.string("note")
    t.datetime("rated_at")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["lexeme_id"], name: "index_pronunciation_recordings_on_lexeme_id")
    t.index(["user_id"], name: "index_pronunciation_recordings_on_user_id")
    t.index(["verdict", "created_at"], name: "index_pronunciation_recordings_on_verdict_and_time")
  end

  create_table("reading_texts", force: :cascade) do |t|
    t.string("author")
    t.text("body", null: false)
    t.jsonb("body_data", default: {}, null: false)
    t.bigint("collection_id")
    t.bigint("content_source_id")
    t.datetime("created_at", null: false)
    t.integer("kind", default: 0, null: false)
    t.string("level_tag")
    t.boolean("restricted", default: false, null: false)
    t.string("source")
    t.string("source_url")
    t.string("title", null: false)
    t.datetime("updated_at", null: false)
    t.bigint("user_id")
    t.index(["collection_id"], name: "index_reading_texts_on_collection_id")
    t.index(["content_source_id"], name: "index_reading_texts_on_content_source_id")
    t.index(["kind"], name: "index_reading_texts_on_kind")
    t.index(["restricted"], name: "index_reading_texts_on_restricted")
    t.index(["source_url"], name: "index_reading_texts_on_source_url", unique: true, where: "(source_url IS NOT NULL)")
    t.index(["user_id"], name: "index_reading_texts_on_user_id")
  end

  create_table("register_samples", force: :cascade) do |t|
    t.bigint("content_source_id", null: false)
    t.datetime("created_at", null: false)
    t.bigint("n", default: 0, null: false)
    t.string("text", null: false)
    t.datetime("updated_at", null: false)
    t.index(["content_source_id", "text"], name: "index_register_samples_unique", unique: true)
    t.index(["text"], name: "index_register_samples_on_text")
  end

  create_table("reminder_deliveries", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.string("trigger", null: false)
    t.integer("count", default: 0, null: false)
    t.string("path", null: false)
    t.string("locale", null: false)
    t.datetime("sent_at")
    t.datetime("clicked_at")
    t.string("error")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["created_at"], name: "index_reminder_deliveries_on_created_at")
    t.index(["user_id", "created_at"], name: "index_reminder_deliveries_on_user_id_and_created_at")
  end

  create_table("research_contacts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade) do |t|
    t.string("name", limit: 100)
    t.string("email", limit: 254)
    t.boolean("credit", default: false, null: false)
    t.boolean("results", default: false, null: false)
    t.string("edition", null: false)
    t.date("created_on", null: false)
    t.check_constraint("NOT credit OR name IS NOT NULL", name: "research_contacts_credit_name")
    t.check_constraint("NOT results OR email IS NOT NULL", name: "research_contacts_results_email")
    t.check_constraint("credit OR results", name: "research_contacts_purpose")
    t.check_constraint(
      "edition::text = ANY (ARRAY['tw'::character varying, 'cn'::character varying]::text[])",
      name: "research_contacts_edition"
    )
  end

  create_table("research_participants", force: :cascade) do |t|
    t.string("token", null: false)
    t.string("edition", null: false)
    t.jsonb("background", default: {}, null: false)
    t.text("comment")
    t.integer("batches_done", default: 0, null: false)
    t.string("source_code", limit: 32)
    t.datetime("consented_at")
    t.boolean("contact_left", default: false, null: false)
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["token"], name: "index_research_participants_on_token", unique: true)
    t.check_constraint(
      "edition::text = ANY (ARRAY['tw'::character varying, 'cn'::character varying]::text[])",
      name: "research_participants_edition"
    )
  end

  create_table("research_ratings", force: :cascade) do |t|
    t.bigint("research_participant_id", null: false)
    t.string("item_key", null: false)
    t.integer("verdict", limit: 2)
    t.text("note")
    t.integer("elapsed_ms")
    t.integer("batch")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["item_key"], name: "index_research_ratings_on_item_key")
    t.index(
      ["research_participant_id", "item_key"],
      name: "index_research_ratings_on_research_participant_id_and_item_key",
      unique: true
    )
    t.check_constraint("verdict >= 1 AND verdict <= 4", name: "research_ratings_verdict_range")
  end

  create_table("scan_credentials", force: :cascade) do |t|
    t.text("secret")
    t.string("hint")
    t.datetime("set_at")
    t.date("expires_on")
    t.date("expiry_warned_on")
    t.string("state", default: "unchecked", null: false)
    t.string("checked_digest")
    t.datetime("checked_at")
    t.datetime("rejected_at")
    t.string("model")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.check_constraint("id = 1", name: "scan_credentials_single_row")
    t.check_constraint(
      "state::text = ANY (ARRAY['unchecked'::character varying, 'ok'::character varying, 'rejected'::character varying]::text[])",
      name: "scan_credentials_state"
    )
  end

  create_table("scan_pauses", force: :cascade) do |t|
    t.string("reason", null: false)
    t.datetime("resumes_at", null: false)
    t.datetime("created_at", null: false)
    t.index(["resumes_at"], name: "index_scan_pauses_on_resumes_at")
  end

  create_table("scans", force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.date("day", null: false)
    t.string("client_digest")
    t.integer("state", default: 0, null: false)
    t.boolean("counted", default: true, null: false)
    t.string("failure")
    t.string("legibility")
    t.text("text")
    t.string("changed_chars", default: [], null: false, array: true)
    t.string("model")
    t.integer("bytes", null: false)
    t.integer("width", null: false)
    t.integer("height", null: false)
    t.integer("input_tokens")
    t.integer("output_tokens")
    t.integer("latency_ms")
    t.datetime("started_at")
    t.datetime("finished_at")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.text("edited_text")
    t.jsonb("terms")
    t.datetime("terms_at")
    t.index(
      ["client_digest", "created_at"],
      name: "index_scans_on_client_digest_and_created_at",
      where: "(client_digest IS NOT NULL)"
    )
    t.index(["created_at"], name: "index_scans_in_flight", where: "(state = ANY (ARRAY[0, 1]))")
    t.index(["created_at"], name: "index_scans_on_created_at")
    t.index(["user_id", "day"], name: "index_scans_on_user_id_and_day")
  end

  create_table("sense_examples", force: :cascade) do |t|
    t.bigint("content_source_id", null: false)
    t.datetime("created_at", null: false)
    t.integer("kind", default: 0, null: false)
    t.bigint("lexeme_id")
    t.bigint("lexeme_sense_id", null: false)
    t.integer("position", default: 0, null: false)
    t.text("text", null: false)
    t.datetime("updated_at", null: false)
    t.index(["content_source_id"], name: "index_sense_examples_on_content_source_id")
    t.index(["lexeme_id"], name: "index_sense_examples_on_lexeme_id")
    t.index(["lexeme_sense_id", "position"], name: "index_sense_examples_on_lexeme_sense_id_and_position")
  end

  create_table("sentence_profiles", force: :cascade) do |t|
    t.datetime("created_at", null: false)
    t.integer("difficulty", default: 0, null: false)
    t.boolean("freq_exact", default: false, null: false)
    t.integer("freq_index")
    t.integer("han_length", default: 0, null: false)
    t.bigint("lexeme_id", null: false)
    t.integer("registers", default: [], null: false, array: true)
    t.integer("source_ids", default: [], null: false, array: true)
    t.boolean("tbcl_exact", default: false, null: false)
    t.integer("tbcl_index")
    t.boolean("tocfl_exact", default: false, null: false)
    t.integer("tocfl_index")
    t.integer("unknown_count", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.index(["difficulty"], name: "index_sentence_profiles_on_difficulty")
    t.index(["freq_index", "difficulty"], name: "index_sentence_profiles_on_freq")
    t.index(["lexeme_id"], name: "index_sentence_profiles_on_lexeme_id", unique: true)
    t.index(["registers"], name: "index_sentence_profiles_on_registers", using: :gin)
    t.index(["source_ids"], name: "index_sentence_profiles_on_source_ids", using: :gin)
    t.index(["tbcl_index", "difficulty"], name: "index_sentence_profiles_on_tbcl")
    t.index(["tocfl_index", "difficulty"], name: "index_sentence_profiles_on_tocfl")
  end

  create_table("sentence_words", force: :cascade) do |t|
    t.integer("gdex", limit: 2, default: 0, null: false)
    t.bigint("lexeme_id", null: false)
    t.bigint("sentence_id", null: false)
    t.index(
      ["lexeme_id", "gdex"],
      name: "index_sentence_words_by_quality",
      order: {gdex: :desc},
      include: ["sentence_id"]
    )
    t.index(["sentence_id", "lexeme_id"], name: "index_sentence_words_unique", unique: true)
  end

  create_table("settings", force: :cascade) do |t|
    t.datetime("created_at", null: false)
    t.jsonb("data", default: {}, null: false)
    t.datetime("updated_at", null: false)
  end

  create_table("sign_in_codes", force: :cascade) do |t|
    t.string("email", null: false)
    t.string("digest", null: false)
    t.integer("attempts", default: 0, null: false)
    t.datetime("used_at")
    t.datetime("created_at", null: false)
    t.index(["created_at"], name: "index_sign_in_codes_on_created_at")
    t.index(["email", "created_at"], name: "index_sign_in_codes_on_email_and_created_at")
  end

  create_table("solid_cache_entries", force: :cascade) do |t|
    t.integer("byte_size", null: false)
    t.datetime("created_at", null: false)
    t.binary("key", null: false)
    t.bigint("key_hash", null: false)
    t.binary("value", null: false)
    t.index(["byte_size"], name: "index_solid_cache_entries_on_byte_size")
    t.index(["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size")
    t.index(["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true)
  end

  create_table("solid_errors", force: :cascade) do |t|
    t.text("exception_class", null: false)
    t.text("message", null: false)
    t.text("severity", null: false)
    t.text("source")
    t.datetime("resolved_at")
    t.string("fingerprint", limit: 64, null: false)
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["fingerprint"], name: "index_solid_errors_on_fingerprint", unique: true)
    t.index(["resolved_at"], name: "index_solid_errors_on_resolved_at")
  end

  create_table("solid_errors_occurrences", force: :cascade) do |t|
    t.bigint("error_id", null: false)
    t.text("backtrace")
    t.json("context")
    t.datetime("created_at", null: false)
    t.datetime("updated_at", null: false)
    t.index(["error_id"], name: "index_solid_errors_occurrences_on_error_id")
  end

  create_table("study_plans", force: :cascade) do |t|
    t.datetime("created_at", null: false)
    t.date("target_date", null: false)
    t.string("target_level", null: false)
    t.datetime("updated_at", null: false)
    t.bigint("user_id", null: false)
    t.index(["user_id"], name: "index_study_plans_on_user_id_unique", unique: true)
  end

  create_table("syllable_skills", force: :cascade) do |t|
    t.integer("best", default: 0, null: false)
    t.datetime("created_at", null: false)
    t.integer("error_counts", default: [], null: false, array: true)
    t.float("ewma_final")
    t.float("ewma_initial")
    t.float("ewma_medial")
    t.float("ewma_overall")
    t.float("ewma_tone")
    t.datetime("first_seen_at")
    t.integer("heard_tones", default: [], null: false, array: true)
    t.datetime("last_seen_at")
    t.integer("n", default: 0, null: false)
    t.integer("n_amber", default: 0, null: false)
    t.integer("n_dark", default: 0, null: false)
    t.integer("n_green", default: 0, null: false)
    t.integer("n_red", default: 0, null: false)
    t.integer("recent", default: [], null: false, array: true)
    t.integer("streak", default: 0, null: false)
    t.string("syllable", null: false)
    t.string("syllable_key", null: false)
    t.integer("tone", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.bigint("user_id", null: false)
    t.integer("z_n", default: [], null: false, array: true)
    t.float("z_sum", default: [], null: false, array: true)
    t.float("ewma_flow")
    t.integer("n_flow", default: 0, null: false)
    t.index(["user_id", "syllable_key"], name: "index_syllable_skills_on_user_id_and_syllable_key", unique: true)
  end

  create_table("textbook_lessons", force: :cascade) do |t|
    t.integer("book", null: false)
    t.datetime("created_at", null: false)
    t.integer("lesson", null: false)
    t.text("summary_html")
    t.text("summary_html_ru")
    t.string("title_en", null: false)
    t.string("title_ru")
    t.string("title_zh")
    t.datetime("updated_at", null: false)
    t.jsonb("vocabulary", default: [], null: false)
    t.jsonb("content", default: {}, null: false)
    t.index(["book", "lesson"], name: "index_textbook_lessons_on_book_and_lesson", unique: true)
  end

  create_table("user_days", primary_key: ["user_id", "day"], force: :cascade) do |t|
    t.bigint("user_id", null: false)
    t.date("day", null: false)
    t.index(["day"], name: "index_user_days_on_day")
  end

  create_table("users", force: :cascade) do |t|
    t.boolean("admin", default: false, null: false)
    t.datetime("created_at", null: false)
    t.string("email", null: false)
    t.datetime("email_verified_at")
    t.text("google_access_token")
    t.string("google_email")
    t.text("google_refresh_token")
    t.datetime("google_token_expires_at")
    t.string("google_uid")
    t.string("locale", default: "en", null: false)
    t.string("name")
    t.string("password_digest", null: false)
    t.jsonb("prefs", default: {}, null: false)
    t.boolean("restricted_content", default: false, null: false)
    t.datetime("updated_at", null: false)
    t.datetime("last_seen_at")
    t.integer("visits_count", default: 0, null: false)
    t.text("google_scopes")
    t.datetime("newsletter_unsubscribed_at")
    t.string("time_zone")
    t.string("previous_time_zone")
    t.datetime("reminders_off_at")
    t.string("country")
    t.string("changelog_seen_version")
    t.string("han_font", default: "tw_kai", null: false)
    t.index("lower((email)::text)", name: "index_users_on_lower_email", unique: true)
    t.index(["google_uid"], name: "index_users_on_google_uid", unique: true, where: "(google_uid IS NOT NULL)")
  end

  create_table("voice_profiles", force: :cascade) do |t|
    t.datetime("calibrated_at")
    t.string("calibration_locale")
    t.datetime("created_at", null: false)
    t.string("declared_gender")
    t.jsonb("f0_by_tone", default: {}, null: false)
    t.integer("f0_hist", default: [], array: true)
    t.float("f1_ref")
    t.float("f2_ref")
    t.float("f3_ref")
    t.integer("n_attempts", default: 0, null: false)
    t.integer("n_calibration_frames", default: 0, null: false)
    t.datetime("updated_at", null: false)
    t.bigint("user_id", null: false)
    t.index(["user_id"], name: "index_voice_profiles_on_user_id", unique: true)
  end

  add_foreign_key("activity_events", "users")
  add_foreign_key("collection_group_items", "collection_groups", on_delete: :cascade)
  add_foreign_key("collection_group_items", "collections", on_delete: :cascade)
  add_foreign_key("collection_groups", "users", on_delete: :cascade)
  add_foreign_key("collection_items", "collections", on_delete: :cascade)
  add_foreign_key("collection_items", "lexemes", on_delete: :cascade)
  add_foreign_key("collections", "users")
  add_foreign_key("course_completions", "users", on_delete: :cascade)
  add_foreign_key("course_feedbacks", "users", on_delete: :cascade)
  add_foreign_key("deck_share_acceptances", "collection_groups", on_delete: :nullify)
  add_foreign_key("deck_share_acceptances", "collections", on_delete: :nullify)
  add_foreign_key("deck_share_acceptances", "deck_shares", on_delete: :cascade)
  add_foreign_key("deck_share_acceptances", "users", on_delete: :cascade)
  add_foreign_key("deck_shares", "collection_groups", on_delete: :nullify)
  add_foreign_key("deck_shares", "collections", on_delete: :nullify)
  add_foreign_key("deck_shares", "users", on_delete: :cascade)
  add_foreign_key("exercise_answers", "users", on_delete: :cascade)
  add_foreign_key("graded_completions", "users", on_delete: :cascade)
  add_foreign_key("lexeme_content_sources", "content_sources")
  add_foreign_key("lexeme_content_sources", "lexemes")
  add_foreign_key("lexeme_links", "lexemes", column: "child_id")
  add_foreign_key("lexeme_links", "lexemes", column: "parent_id")
  add_foreign_key("lexeme_memories", "lexemes")
  add_foreign_key("lexeme_memories", "users")
  add_foreign_key("lexeme_reviews", "lexeme_memories")
  add_foreign_key("lexeme_reviews", "lexemes")
  add_foreign_key("lexeme_reviews", "users")
  add_foreign_key("lexeme_senses", "content_sources")
  add_foreign_key("lexeme_senses", "lexemes")
  add_foreign_key("mail_events", "users", on_update: :cascade, on_delete: :nullify)
  add_foreign_key("mail_links", "users", on_update: :cascade, on_delete: :cascade)
  add_foreign_key("newsletter_deliveries", "newsletters", on_delete: :cascade)
  add_foreign_key("newsletter_deliveries", "users", on_delete: :cascade)
  add_foreign_key("newsletter_images", "newsletters", on_delete: :cascade)
  add_foreign_key("placement_tests", "users")
  add_foreign_key("pronunciation_attempts", "lexemes")
  add_foreign_key("pronunciation_attempts", "users")
  add_foreign_key("pronunciation_recordings", "lexemes", on_delete: :nullify)
  add_foreign_key("pronunciation_recordings", "users", on_delete: :cascade)
  add_foreign_key("reading_texts", "collections")
  add_foreign_key("reading_texts", "content_sources")
  add_foreign_key("reading_texts", "users")
  add_foreign_key("register_samples", "content_sources", on_delete: :cascade)
  add_foreign_key("reminder_deliveries", "users", on_delete: :cascade)
  add_foreign_key("research_ratings", "research_participants", on_delete: :cascade)
  add_foreign_key("scans", "users", on_delete: :cascade)
  add_foreign_key("sense_examples", "content_sources")
  add_foreign_key("sense_examples", "lexeme_senses")
  add_foreign_key("sense_examples", "lexemes")
  add_foreign_key("sentence_profiles", "lexemes")
  add_foreign_key("sentence_words", "lexemes", column: "sentence_id", on_delete: :cascade)
  add_foreign_key("sentence_words", "lexemes", on_delete: :cascade)
  add_foreign_key("solid_errors_occurrences", "solid_errors", column: "error_id")
  add_foreign_key("study_plans", "users")
  add_foreign_key("syllable_skills", "users")
  add_foreign_key("user_days", "users", on_delete: :cascade)
  add_foreign_key("voice_profiles", "users")
end
