# frozen_string_literal: true

module Huayu
  class TocflExam
    Level = Data.define(:number, :novice, :zh, :band, :cefr, :words, :listening, :reading)

    LEVELS = [
      Level.new(
        number: 1,
        novice: true,
        zh: "準備級一級",
        band: nil,
        cefr: nil,
        words: nil,
        listening: 190,
        reading: 195
      ),
      Level.new(
        number: 2,
        novice: true,
        zh: "準備級二級",
        band: nil,
        cefr: nil,
        words: nil,
        listening: 295,
        reading: 305
      ),
      Level.new(
        number: 1,
        novice: false,
        zh: "入門級",
        band: "A",
        cefr: "A1",
        words: "500",
        listening: 355,
        reading: 355
      ),
      Level.new(
        number: 2,
        novice: false,
        zh: "基礎級",
        band: "A",
        cefr: "A2",
        words: "1,000",
        listening: 435,
        reading: 450
      ),
      Level.new(
        number: 3,
        novice: false,
        zh: "進階級",
        band: "B",
        cefr: "B1",
        words: "2,500",
        listening: 480,
        reading: 490
      ),
      Level.new(
        number: 4,
        novice: false,
        zh: "高階級",
        band: "B",
        cefr: "B2",
        words: "5,000",
        listening: 555,
        reading: 570
      ),
      Level.new(
        number: 5,
        novice: false,
        zh: "流利級",
        band: "C",
        cefr: "C1",
        words: "8,000",
        listening: 600,
        reading: 610
      ),
      Level.new(
        number: 6,
        novice: false,
        zh: "精通級",
        band: "C",
        cefr: "C2",
        words: "8,000+",
        listening: 655,
        reading: 690
      )
    ].freeze

    MAX_SCORE = 700

    OFFICIAL = {
      registration: "https://tocfl.edu.tw/TW/",
      schedule: "https://tocfl.edu.tw/tocfl/index.php/sign_up/tw/list/1",
      standards: "https://tocfl.edu.tw/tocfl/index.php/test/cat/list/3",
      scholarships: "https://tocfl.edu.tw/tocfl/index.php/certificate/scholarship",
      papers: "https://tocfl.edu.tw/tocfl/index.php/exam/test/page/1",
      mock: "https://tocfl.edu.tw/tocfl/index.php/exam/test/page/1",
      real: "https://tocfl.edu.tw/tocfl/index.php/exam/study_resources/page/7",
      bank: "https://tocfl.edu.tw/tocfl/index.php/exam/test/page/1",
      speaking: "https://tocfl.edu.tw/tocfl/index.php/exam/test/page/37",
      guides: "https://tocfl.edu.tw/tocfl/index.php/exam/study_resources/page/3"
    }.freeze

    FREE_COURSE = "https://www.huayuworld.org/Ebook/LearnMandarin"
    FREE_COURSE_EDITIONS = %w[en vi de id].freeze

    def self.free_course(locale = I18n.locale) = (FREE_COURSE if FREE_COURSE_EDITIONS.include?(locale.to_s))

    Guide = Data.define(:number, :title, :topic, :parts, :edition) do
      def part_url(part) = "https://tocfl.edu.tw/tocfl/assets/files/studyguide/#{topic}_part#{part}_#{edition}.pdf"
    end

    GUIDES = [
      Guide.new(number: "1", title: "旅行", topic: "topic1", parts: 4, edition: "202301"),
      Guide.new(number: "2", title: "購物", topic: "topic2", parts: 3, edition: "202304"),
      Guide.new(number: "3", title: "工作", topic: "topic3", parts: 3, edition: "202307"),
      Guide.new(number: "4", title: "教育", topic: "topic4", parts: 3, edition: "202310"),
      Guide.new(number: "5", title: "日常生活", topic: "topic5", parts: 3, edition: "202403"),
      Guide.new(number: "6", title: "房屋與家庭、環境", topic: "topic6", parts: 3, edition: "202406"),
      Guide.new(number: "7", title: "與他人的關係", topic: "topic7", parts: 3, edition: "202409"),
      Guide.new(number: "8", title: "飲食", topic: "topic8", parts: 3, edition: "202412"),
      Guide.new(number: "9.1", title: "健康及身體照顧", topic: "topic9", parts: 4, edition: "202411"),
      Guide.new(number: "9.2", title: "健康及身體照顧", topic: "topic9", parts: 4, edition: "202412")
    ].freeze
  end
end
