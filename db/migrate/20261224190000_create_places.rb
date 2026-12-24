# frozen_string_literal: true

class CreatePlaces < ActiveRecord::Migration[8.1]
  def change
    create_table("places") do |t|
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
      t.index(%w[text trust], opclass: {text: :varchar_pattern_ops})
    end
  end
end
