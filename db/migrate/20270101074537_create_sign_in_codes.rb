# frozen_string_literal: true

class CreateSignInCodes < ActiveRecord::Migration[8.1]
  def change
    create_table("sign_in_codes") do |t|
      t.string("email", null: false)
      t.string("digest", null: false)
      t.integer("attempts", null: false, default: 0)
      t.datetime("used_at")
      t.datetime("created_at", null: false)
    end

    add_index("sign_in_codes", %w[email created_at])
    add_index("sign_in_codes", "created_at")
  end
end
