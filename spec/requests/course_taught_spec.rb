# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Course lesson line on word, grammar and character pages" do
  let(:data) do
    CourseFixture::DATA.deep_dup.tap do |rows|
      rows["lessons"][1]["vocabulary"] = [
        {"zh" => "杯", "pos" => "m.w.", "tier" => "list"},
        {"zh" => "公分", "pos" => "m.w.", "tier" => "list"},
        {"zh" => "臺啤", "pos" => "n.", "tier" => "list"}
      ]
      rows["lessons"][2]["vocabulary"] = [
        {"zh" => "歡迎", "pos" => "v.", "tier" => "list"},
        {"zh" => "蛤", "pos" => "ptc.", "tier" => "list"}
      ]
    end
  end

  before do
    use_course_fixture(data)
    create(:lexeme, kind: :word, text: "歡迎", meanings: {"en" => "to welcome"})
    create(:lexeme, kind: :word, text: "電腦", meanings: {"en" => "computer"})
    create(:lexeme, kind: :word, text: "公分", meanings: {"en" => "centimeter"})
    create(:lexeme, kind: :word, text: "台啤", meanings: {"en" => "Taiwan Beer"})
    create(:lexeme, kind: :measure_word, text: "杯", meanings: {"en" => "cup of"}, data: {"category" => "containers"})
    %w[歡 迎 電 杯].each { |char| create(:lexeme, kind: :character, text: char, meanings: {"en" => "meaning"}) }
  end

  def course_line
    Nokogiri::HTML(response.body).css("a").find do |link|
      link["href"].to_s.match?(%r{/course/[a-z-]+\z}) && link.text.include?(I18n.t("course.taught_in", number: ""))
    end
  end

  shared_examples("the course line") do
    it "links a dictionary word to the lesson that first teaches it" do
      get(dict_entry_path(text: "歡迎"))

      line = course_line
      expect(line["href"]).to(eq("/en/course/hello"))
      expect(line.text.squish).to(eq("In the course: lesson 1 · 你好"))
      expect(line.at_css("span[lang='zh-TW']").text).to(eq("你好"))
      expect(line.at_css("svg")).to(be_present)
    end

    it "links a grammar point and a character to their first lesson" do
      get(grammar_lesson_path(id: "ma"))
      expect(course_line["href"]).to(eq("/en/course/hello"))

      get(character_path(text: "杯"))
      expect(course_line["href"]).to(eq("/en/course/where-from"))
    end

    it "sends a measure word to the measure-word entry, and to the word when no such entry exists" do
      get(liangci_entry_path(text: "杯"))
      expect(course_line["href"]).to(eq("/en/course/where-from"))

      get(dict_entry_path(text: "公分"))
      expect(course_line["href"]).to(eq("/en/course/where-from"))
    end

    it "finds a word the lesson spells differently" do
      get(dict_entry_path(text: "台啤"))

      expect(course_line["href"]).to(eq("/en/course/where-from"))
    end

    it "follows a word the dictionary hands over to its particle page" do
      create(:lexeme, kind: :word, text: "蛤", meanings: {"en" => "huh"})
      create(
        :lexeme,
        kind: :particle,
        text: "蛤",
        meanings: {"en" => "huh?"},
        data: {"sole_sense" => true, "family" => "taiwan"}
      )

      get(dict_entry_path(text: "蛤"))
      follow_redirect!

      expect(request.path).to(eq("/en/zhuci/%E8%9B%A4"))
      expect(course_line["href"]).to(eq("/en/course/scooters"))
    end

    it "shows nothing for what the course does not teach" do
      get(dict_entry_path(text: "電腦"))
      expect(response).to(have_http_status(:ok))
      expect(course_line).to(be_nil)

      get(character_path(text: "電"))
      expect(response).to(have_http_status(:ok))
      expect(course_line).to(be_nil)

      get(grammar_lesson_path(id: "shi"))
      expect(response).to(have_http_status(:ok))
      expect(course_line).to(be_nil)
    end
  end

  context("for a guest", :no_auth) do
    it_behaves_like("the course line")
  end

  context("for a learner") do
    it_behaves_like("the course line")
  end

  it "speaks the interface language", :no_auth do
    in_locale(:ru) { get(dict_entry_path(text: "歡迎")) }

    expect(response.body).to(include("В учебнике: урок 1"))
  end
end
