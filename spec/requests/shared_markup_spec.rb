# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Markup shared between readers" do
  around do |example|
    caching = ActionController::Base.perform_caching
    ActionController::Base.perform_caching = true
    with_cache { example.run }
  ensure
    ActionController::Base.perform_caching = caching
  end

  def main(path)
    get(path)
    expect(response).to(have_http_status(:ok), path)
    Nokogiri::HTML5(response.body).at_css("main")
  end

  def tokens(path)
    get(path)
    response.parsed_body
  end

  it "keeps the languages apart and gives the same page the second time", :no_auth do
    %w[/naturalization /laws /syllables /calendar/festivals /metro /course].each do |path|
      english = main("/en#{path}").text
      russian = main("/ru#{path}").text

      expect(russian).to(match(/\p{Cyrillic}/), path)
      expect(russian).not_to(eq(english), path)
      expect(main("/en#{path}").text).to(eq(english), path)
      expect(main("/ru#{path}").text).to(eq(russian), path)
    end
  end

  it "keeps the zhuyin where each reader wants it" do
    sign_in(create(:user, prefs: {"zhuyin_position" => "over"}))
    expect(main("/en/naturalization").css(".zy-over")).to(be_present)

    sign_in(create(:user, prefs: {"zhuyin_position" => "right"}))
    page = main("/en/naturalization")
    expect(page.css(".zy-over")).to(be_empty)
    expect(page.css(".zy-right")).to(be_present)
  end

  it "never shows one learner the progress of another on a level page" do
    word = create(:lexeme, text: "學校", data: {"tbcl_grade" => 1})
    learner = sign_in(create(:user))
    LexemeMemory.create!(user: learner, lexeme: word, activated_at: Time.current, state: :review)
    expect(main("/en/tbcl/1").at_css("a[href='#{dict_entry_path(word.text)}']")["class"]).to(include("bg-primary/10"))

    sign_in(create(:user))
    expect(main("/en/tbcl/1").at_css("a[href='#{dict_entry_path(word.text)}']")["class"]).not_to(include("bg-primary"))
  end

  it "shows a corrected word on a level page at once", :no_auth do
    word = create(:lexeme, text: "學校", readings: {"zhuyin" => "ㄒㄩㄝˊ ㄒㄧㄠˋ"}, data: {"tbcl_grade" => 1})
    main("/en/tbcl/1")
    word.update!(readings: {"zhuyin" => "ㄒㄩㄝˊ ㄐㄧㄠˋ"})

    expect(main("/en/tbcl/1").text).to(include("ㄐㄧㄠ"))
  end

  %w[/naturalization /laws].each do |path|
    it "answers every word of #{path} from one shared list in the reader's language", :no_auth do
      page = main("/en#{path}")
      keys = page.css("[data-token-key]").pluck("data-token-key").uniq
      address = page.at_css("[data-analyzer-tokens-url-value]")["data-analyzer-tokens-url-value"]

      expect(page.css("[data-token]")).to(be_empty)
      expect(tokens(address).keys).to(include(*keys))
      expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))
      expect(tokens(address.sub("/en/", "/ru/")).values.first["href"]).to(start_with("/ru/"))
    end
  end

  describe "the tokens of the forms" do
    around do |example|
      guarded = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = guarded
    end

    def form_tokens
      get("/en/calendar")
      Nokogiri::HTML5(response.body).css("form[action='/en/quick_add'] input[name=authenticity_token]").pluck("value")
    end

    before { %w[年夜飯 紅包].each { |text| create(:lexeme, text:) } }

    it "are one per page and address, fresh on every load, and accepted" do
      sign_in(create(:user))
      first = form_tokens
      second = form_tokens

      expect(first.size).to(be > 1)
      expect(first.uniq.size).to(eq(1))
      expect(second.uniq).not_to(eq(first.uniq))

      lexeme = Lexeme.find_by(text: "紅包")
      expect { post("/en/quick_add", params: {lexeme_id: lexeme.id, authenticity_token: second.first}) }.to(
        change { CollectionItem.where(lexeme:).count }.by(1)
      )
    end
  end
end
