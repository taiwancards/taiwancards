# frozen_string_literal: true

module StarterFixture
  DATA = {
    "lessons" => [
      {
        "slug" => "hello",
        "title" => {"en" => "Hello", "ru" => "Привет"},
        "promise" => {"en" => "You will greet people.", "ru" => "Вы поздороваетесь."},
        "symbols" => %w[ㄋ ㄧ ㄏ ㄠ],
        "words" => [
          {"zh" => "你", "en" => "you"},
          {"zh" => "好", "en" => "good"},
          {"zh" => "你好", "en" => "hello"}
        ],
        "capsule" => {"en" => "Third tone dips.", "ru" => "Третий тон ныряет."},
        "phrase" => {"zh" => "你好！", "zhuyin" => "ㄋㄧˇ ㄏㄠˇ", "en" => "Hello!", "ru" => "Привет!"}
      },
      {
        "slug" => "goodbye",
        "title" => {"en" => "Goodbye", "ru" => "Пока"},
        "symbols" => %w[ㄗ ㄞ ㄐ ㄢ],
        "words" => [{"zh" => "再見", "en" => "goodbye"}],
        "capsule" => {},
        "phrase" => nil
      },
      {
        "slug" => "again",
        "title" => {"en" => "Again", "ru" => "Снова"},
        "symbols" => [],
        "words" => [{"zh" => "你好", "en" => "hello"}],
        "capsule" => {},
        "phrase" => nil
      }
    ]
  }.freeze

  def use_starter_fixture(data = DATA)
    @starter_fixture = true
    Huayu::StarterTrack.reset!
    allow(Huayu::StarterTrack::DATA).to(receive(:value).and_return(data))
  end

  def finish_starter(user, *slugs)
    slugs = Huayu::StarterTrack.lessons.map(&:slug) if slugs.empty?
    slugs.each { |slug| CourseCompletion.record(user:, slug: "#{Learn::Starter::PREFIX}#{slug}", score: 1, total: 1) }
  end
end

RSpec.configure do |config|
  config.include(StarterFixture)
  config.after { Huayu::StarterTrack.reset! if @starter_fixture }
end
