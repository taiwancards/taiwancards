# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Food values" do
  it "shows the values of a dish on its own page and names the agency" do
    create(:lexeme, kind: :word, text: "蚵仔煎", meanings: {"en" => "oyster omelet"})

    get(dict_entry_path(text: "蚵仔煎"))

    expect(response.body).to(include("192 kcal", "食品藥物管理署"))
  end

  it "groups the drinks by sugar and lists the market names" do
    create(:lexeme, kind: :word, text: "鳳梨", meanings: {"en" => "pineapple; good luck"})
    Collection.create!(kind: :everyday, name: "Everyday", position: 1)
    allow_any_instance_of(EverydayController).to(receive(:domain_counts).and_return({"drinks" => 1, "produce" => 1}))

    get(everyday_path(area: "drinks"))
    expect(response.body).to(include("珍珠奶茶(去冰,微糖)", I18n.t("nutrition.notes.drinks")))

    get(everyday_path(area: "produce"))
    expect(response.body).to(include("旺來", "鳳梨"))
    expect(response.body).not_to(include("good luck"))
  end

  it "keeps every value a number and every table row named" do
    rows = Huayu::Nutrition::TABLES.keys.flat_map { |area| Huayu::Nutrition.table(area).flat_map(&:last) }

    expect(rows.size).to(be > 80)
    expect(rows.map(&:name)).to(all(be_present))
    expect(rows.flat_map { |row| row.values.values }).to(all(be_a(Numeric)))
  end
end
