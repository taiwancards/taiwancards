# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::PlaceGazetteerImporter do
  let(:path) { Pathname(Dir.mktmpdir).join("places.jsonl") }
  let(:village) do
    {
      "text" => "長橋里",
      "pinyin" => "cháng qiáo lǐ",
      "zhuyin" => "ㄔㄤˊ ㄑㄧㄠˊ ㄌㄧˇ",
      "kind" => "village",
      "county" => "花蓮縣",
      "town" => "鳳林鎮",
      "en" => "Changqiao Village",
      "lat" => 23.7,
      "lon" => 121.4
    }
  end

  let(:highway) { {"text" => "南方公路", "kind" => "highway", "county" => "", "town" => ""} }

  after { path.dirname.rmtree }

  def import(*rows)
    path.write(rows.map { |row| "#{JSON.generate(row)}\n" }.join)
    described_class.new(path:).call
  end

  it "stores the names with a trust computed from the dictionary" do
    create(:lexeme, kind: :word, text: "合作")
    import(village, highway, village.merge("text" => "合作里"))

    expect(Place.find_by(text: "長橋里")).to(
      have_attributes(
        kind: "village",
        county: "花蓮縣",
        township: "鳳林鎮",
        trust: "free",
        name_en: "Changqiao Village"
      )
    )
    expect(Place.find_by(text: "合作里").trust).to(eq("cued"))
    expect(Place.find_by(text: "南方公路")).to(have_attributes(county: nil, township: nil, pinyin: nil))
  end

  it "removes a name that left the file and keeps the row of one that stayed" do
    import(village, highway)
    kept = Place.find_by(text: "長橋里").id

    result = import(village)

    expect(result).to(have_attributes(total: 1, added: 0, removed: 1))
    expect(Place.pluck(:id)).to(eq([kept]))
  end

  it "keeps the table when the file is not on this machine" do
    import(village)

    described_class.new(path: path.dirname.join("absent.jsonl")).call

    expect(Place.count).to(eq(1))
  end
end
