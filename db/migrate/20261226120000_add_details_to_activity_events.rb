# frozen_string_literal: true

class AddDetailsToActivityEvents < ActiveRecord::Migration[8.1]
  def change
    add_column("activity_events", "details", :jsonb)
  end
end
