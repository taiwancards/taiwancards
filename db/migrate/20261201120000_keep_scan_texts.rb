# frozen_string_literal: true

class KeepScanTexts < ActiveRecord::Migration[8.1]
  def change
    change_table("scans", bulk: true) do |t|
      t.text("edited_text")
      t.jsonb("terms")
      t.datetime("terms_at")
    end
  end
end
