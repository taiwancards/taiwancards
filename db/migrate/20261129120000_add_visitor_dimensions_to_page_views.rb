# frozen_string_literal: true

class AddVisitorDimensionsToPageViews < ActiveRecord::Migration[8.1]
  NAME = "index_page_views_on_dimensions"
  OLD = %w[day path locale source device country].freeze

  def up
    change_table("page_views", bulk: true) do |t|
      t.boolean("signed_in", default: false, null: false)
      t.string("via", default: "", null: false)
    end

    remove_index("page_views", name: NAME)
    add_index("page_views", [*OLD, "signed_in", "via"], unique: true, name: NAME)
  end

  def down
    remove_index("page_views", name: NAME)
    execute(
      <<~SQL
        UPDATE page_views SET views = merged.total
        FROM (SELECT MIN(id) AS keep, SUM(views) AS total FROM page_views GROUP BY #{OLD.join(", ")}) AS merged
        WHERE page_views.id = merged.keep
      SQL
        .squish
    )
    execute(
      <<~SQL
        DELETE FROM page_views
        WHERE id NOT IN (SELECT MIN(id) FROM page_views GROUP BY #{OLD.join(", ")})
      SQL
        .squish
    )
    change_table("page_views", bulk: true) do |t|
      t.remove("signed_in", "via")
    end

    add_index("page_views", OLD, unique: true, name: NAME)
  end
end
