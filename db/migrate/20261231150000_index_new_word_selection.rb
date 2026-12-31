# frozen_string_literal: true

class IndexNewWordSelection < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index(
      :lexemes,
      :id,
      name: "index_lexemes_on_unprompted_pages",
      where: <<~SQL.squish,
        sources ?| ARRAY['Taiwan everyday', 'Taiwan medicine', 'Taiwan games', 'Taiwan places']
        AND NOT data ? 'page'
        AND (
          data->>'domain' = 'intimacy'
          OR data->'placements' @> '[{"domain": "intimacy"}]'
          OR data->>'register' = 'vulgar'
          OR data->>'insult' = 'true'
        )
      SQL
      algorithm: :concurrently
    )
    add_index(
      :lexemes,
      :id,
      name: "index_lexemes_on_china_side",
      where: "COALESCE(data->'page'->>'china_everyday', data->>'china_everyday') = 'false'",
      algorithm: :concurrently
    )
    add_index(
      :lexemes,
      %i[freq_rank id],
      name: "index_lexemes_on_everyday_taiwan",
      where: "data->>'taiwan_only' = 'true' AND data->>'tier' = '1'",
      algorithm: :concurrently
    )
    add_index(
      :lexemes,
      %i[level_index freq_rank moe_index text],
      name: "index_lexemes_curriculum_order",
      where: "kind IN (0, 1)",
      algorithm: :concurrently
    )
  end
end
