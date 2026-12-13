# frozen_string_literal: true

class ResearchAnnotation < ActiveRecord::Migration[8.1]
  def change
    create_table("research_participants") do |t|
      t.string("token", null: false)
      t.string("edition", null: false)
      t.jsonb("background", null: false, default: {})
      t.text("comment")
      t.integer("batches_done", null: false, default: 0)
      t.string("source_code", limit: 32)
      t.datetime("consented_at")
      t.boolean("contact_left", null: false, default: false)
      t.timestamps
    end

    add_index("research_participants", "token", unique: true)
    add_check_constraint(
      "research_participants",
      "edition IN ('tw', 'cn')",
      name: "research_participants_edition"
    )

    create_table("research_ratings") do |t|
      t.references("research_participant", null: false, index: false, foreign_key: {on_delete: :cascade})
      t.string("item_key", null: false)
      t.integer("verdict", limit: 2)
      t.jsonb("marks", null: false, default: [])
      t.text("note")
      t.integer("elapsed_ms")
      t.integer("batch")
      t.timestamps
    end

    add_index("research_ratings", %w[research_participant_id item_key], unique: true)
    add_index("research_ratings", "item_key")
    add_check_constraint("research_ratings", "verdict BETWEEN 1 AND 4", name: "research_ratings_verdict_range")

    create_table("research_contacts", id: :uuid) do |t|
      t.string("name", limit: 100)
      t.string("email", limit: 254)
      t.boolean("credit", null: false, default: false)
      t.boolean("results", null: false, default: false)
      t.string("edition", null: false)
      t.date("created_on", null: false)
    end

    add_check_constraint("research_contacts", "edition IN ('tw', 'cn')", name: "research_contacts_edition")
    add_check_constraint("research_contacts", "credit OR results", name: "research_contacts_purpose")
    add_check_constraint("research_contacts", "NOT credit OR name IS NOT NULL", name: "research_contacts_credit_name")
    add_check_constraint(
      "research_contacts",
      "NOT results OR email IS NOT NULL",
      name: "research_contacts_results_email"
    )
  end
end
