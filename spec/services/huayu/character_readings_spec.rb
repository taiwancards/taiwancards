# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CharacterReadings do
  let(:io) { StringIO.new }
  let(:dictionary) { {"劻" => {"pinyin" => "kuāng", "zhuyin" => "ㄎㄨㄤ"}} }
  let(:asked) { [] }

  let(:dictionaries) do
    lambda do |scope|
      scope.each do |lexeme|
        reading = dictionary[lexeme.text]
        lexeme.update!(readings: reading, data: lexeme.data.merge("readings" => [reading])) if reading
      end
    end
  end

  let(:cns) do
    table = {
      "劻" => [{"pinyin" => "kuāng", "zhuyin" => "ㄎㄨㄤ"}],
      "硓" => [{"pinyin" => "lǎo", "zhuyin" => "ㄌㄠˇ"}]
    }
    seen = asked
    Class
      .new do
        define_method(:call) do |characters|
          seen.concat(characters)
          table.slice(*characters)
        end
      end
      .new
  end

  def fill(scope) = described_class.new(io:, dictionaries:, cns:).call(scope)

  it "takes the Ministry dictionary first and 全字庫 only for what the dictionary lacks" do
    words = create(:lexeme, :character, text: "劻")
    stone = create(:lexeme, :character, text: "硓")
    bare = create(:lexeme, :character, text: "𥑮")

    expect(fill(Lexeme.where(id: [words.id, stone.id, bare.id]))).to(eq(1))

    expect(asked).to(contain_exactly("硓", "𥑮"))
    expect(stone.reload.readings).to(eq({"pinyin" => "lǎo", "zhuyin" => "ㄌㄠˇ"}))
    expect(stone.reading_set).to(eq([{"pinyin" => "lǎo", "zhuyin" => "ㄌㄠˇ"}]))
    expect(bare.reload.reading_set).to(be_empty)
    expect(io.string).to(include("readings from 全字庫 for new characters: 1"))
  end

  it "leaves rows outside the scope and rows that already have a reading untouched" do
    known = create(:lexeme, :character, text: "硓", readings: {"pinyin" => "lào", "zhuyin" => "ㄌㄠˋ"})
    outside = create(:lexeme, :character, text: "劻")

    fill(Lexeme.where(id: known.id))

    expect(known.reload.readings).to(eq({"pinyin" => "lào", "zhuyin" => "ㄌㄠˋ"}))
    expect(outside.reload.reading_set).to(be_empty)
  end
end
