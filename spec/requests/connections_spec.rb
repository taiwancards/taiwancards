# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Links between the sections" do
  def linked(path)
    get(path)
    expect(response).to(have_http_status(:ok), path)
    Nokogiri::HTML(response.body)
  end

  def cards(text)
    linked(dict_entry_path(text:)).css("[data-connections] a").map { |link| CGI.unescape(link["href"]) }
  end

  it "leads from a legal word to its article and from a paper to the same subject in law" do
    create(:lexeme, kind: :word, text: "押金", meanings: {"en" => "deposit"})

    expect(cards("押金")).to(include("/en/laws/housing#rental-deposit"))
    expect(linked(notices_situation_path(situation: "home")).css("nav a").pluck("href")).to(include("/en/laws/housing"))
  end

  it "leads from a drink to its sugar and from a station to the metro" do
    create(:lexeme, kind: :word, text: "珍珠奶茶", meanings: {"en" => "bubble tea"})
    create(:lexeme, kind: :word, text: "動物園", meanings: {"en" => "zoo"})

    expect(cards("珍珠奶茶")).to(include("/en/everyday?area=drinks&open=nutrition#nutrition"))
    expect(cards("動物園")).to(include("/en/metro"))
  end

  it "leads from tea to the kinds of tea and to the sugar, and back to the dictionary" do
    create(:lexeme, kind: :word, text: "茶", meanings: {"en" => "tea"})
    create(:lexeme, kind: :word, text: "綠茶", meanings: {"en" => "green tea"})
    Collection.create!(kind: :everyday, name: "Everyday", position: 1)
    allow_any_instance_of(EverydayController).to(receive(:domain_counts).and_return({"drinks" => 1}))

    expect(cards("茶")).to(
      include("/en/everyday?area=drinks#tea", "/en/everyday?area=drinks&open=nutrition#nutrition")
    )
    document = linked(everyday_path(area: "drinks", open: "nutrition"))
    expect(document.css("#tea a").map { |link| CGI.unescape(link["href"]) }).to(include("/en/dict/綠茶"))
    expect(document.at_css("details#nutrition[open]")).to(be_present)
  end

  it "keeps quiet about a word that no section teaches" do
    create(:lexeme, kind: :word, text: "蟋蟀罐", meanings: {"en" => "cricket jar"})

    expect(cards("蟋蟀罐")).to(be_empty)
  end

  it "opens every related page of every section" do
    controller = ApplicationController.new.tap { |instance| instance.request = ActionDispatch::TestRequest.create }
    links = RelatedHelper::RELATED.keys.flat_map { |key| controller.view_context.related_links(key) }

    expect(links.map(&:label)).to(all(be_present))
    links.map(&:path).uniq.each { |path| linked(path) }
  end
end
