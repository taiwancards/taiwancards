# frozen_string_literal: true

class AddHanFontToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column("users", "han_font", :string, null: false, default: "tw_kai")
  end
end
