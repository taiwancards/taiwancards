# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::CardExample do
  let(:user) { create(:user) }
  let(:weather) { create(:lexeme, kind: :word, text: "天氣") }

  after { Current.reset }

  def sentence(meanings: {}, level: 1, gdex: 0, **attributes)
    create(:lexeme, :sentence, meanings:, level:, **attributes).tap do |row|
      SentenceWord.create!(sentence: row, lexeme: weather, gdex:)
    end
  end

  def pick(locale: :ru) = described_class.for(weather, user:, locale:)

  it "prefers a sentence translated into the learner's language" do
    sentence(meanings: {"en" => "Nice weather."}, level: 1, gdex: 9)
    own = sentence(meanings: {"ru" => "Хорошая погода."}, level: 3)

    expect(pick).to(eq(own))
  end

  it "falls back to an English translation" do
    sentence(meanings: {}, level: 1, gdex: 9)
    english = sentence(meanings: {"en" => "Nice weather."}, level: 3)

    expect(pick).to(eq(english))
  end

  it "gives no example where the edition never shows English translations" do
    sentence(meanings: {"en" => "Nice weather."})

    expect(pick(locale: :ja)).to(be_nil)
  end

  it "gives no example when nothing is translated" do
    sentence(meanings: {"vi" => "Trời đẹp."})

    expect(pick).to(be_nil)
  end

  it "picks the easiest sentence first" do
    sentence(meanings: {"ru" => "Сложно."}, level: 4, gdex: 9)
    easy = sentence(meanings: {"ru" => "Просто."}, level: 1)

    expect(pick).to(eq(easy))
  end

  it "passes over a sentence shorter than six characters while a longer one exists" do
    sentence(text: "天氣好。", meanings: {"ru" => "Погода хорошая."}, level: 1, gdex: 9)
    long = sentence(meanings: {"ru" => "Длинная фраза."}, level: 3)

    expect(pick).to(eq(long))
  end

  it "still takes a short sentence when it is the only one" do
    short = sentence(text: "天氣好。", meanings: {"ru" => "Погода хорошая."})

    expect(pick).to(eq(short))
  end

  it "uses the quality rank between equally easy sentences" do
    sentence(meanings: {"ru" => "Хуже."}, gdex: 1)
    better = sentence(meanings: {"ru" => "Лучше."}, gdex: 8)

    expect(pick).to(eq(better))
  end

  it "never picks a sentence the learner may not see" do
    sentence(meanings: {"ru" => "Закрыто."}, gdex: 9, restricted: true)
    open = sentence(meanings: {"ru" => "Открыто."}, gdex: 1)

    expect(pick).to(eq(open))
  end
end
