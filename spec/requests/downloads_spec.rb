# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Downloads", :no_auth do
  let(:reader) { create(:user) }

  before do
    files = {"zhuyin" => {"file" => "ab/one.pdf"}, "pinyin" => {"file" => "cd/two.pdf"}}
    allow(Huayu::CharacterSheetPdfs::DATA).to(receive(:value).and_return({"1" => {"ru" => files}}))
  end

  def journal = ActivityEvent.where(user: reader, controller: "downloads")

  it "asks a guest to sign in, names the reason and remembers the page of the file" do
    get("/ru/downloads/characters/1/zhuyin")

    expect(response).to(redirect_to("/ru/login?reason=download&return_to=%2Fru%2Ftbcl%2F1%2Fcharacters"))
    expect(response.headers["Cache-Control"].to_s).not_to(include("public"))

    follow_redirect!
    expect(response.body).to(include(ERB::Util.html_escape(I18n.t("auth.login_download", locale: :ru))))
    expect(session[:return_to]).to(eq("/ru/tbcl/1/characters"))
  end

  it "keeps every kind of file behind the sign-in" do
    %w[characters/1/pinyin tbcl/2 tocfl/5 calligraphy/plan/1].each do |path|
      get("/ru/downloads/#{path}")

      expect(response.location).to(include("/ru/login?reason=download"), path)
    end
  end

  it "sends a signed-in reader to the file and keeps the settings in the journal" do
    sign_in(create(:user, locale: "ru").tap { |user| allow(self).to(receive(:reader).and_return(user)) })

    get("/ru/downloads/characters/1/pinyin")

    expect(response.location).to(include("/sheets/cd/two.pdf"))
    expect(journal.last.details).to(eq("file" => "characters", "level" => 1, "readings" => "pinyin"))
  end

  it "answers not found for a file that does not exist" do
    sign_in(reader)

    %w[characters/1/roman characters/2/pinyin calligraphy/none/1].each do |path|
      get("/en/downloads/#{path}")

      expect(response).to(have_http_status(:not_found), path)
    end
  end

  it "keeps what was printed, only the known settings and none of them long" do
    sign_in(reader)
    settings = {cell: "20", text: "臺" * 500, secret: "x", grid: ""}

    post("/en/downloads/print", params: {sheet: "copybook", settings:}, as: :json)

    expect(response).to(have_http_status(:no_content))
    expect(journal.last.details).to(eq("print" => "copybook", "cell" => "20", "text" => "臺" * 60))
  end

  it "refuses a print report from a guest or about an unknown sheet" do
    post("/en/downloads/print", params: {sheet: "copybook"}, as: :json)
    expect(response.location).to(include("/en/login"))

    sign_in(reader)
    post("/en/downloads/print", params: {sheet: "other"}, as: :json)
    expect(response).to(have_http_status(:unprocessable_content))
    expect(journal).to(be_empty)
  end

  it "shows the owner what was downloaded and with which settings" do
    ActivityEvent.create!(
      user: reader,
      controller: "downloads",
      action: "characters",
      verb: "GET",
      path: "/downloads/characters/1/pinyin",
      details: {file: "characters", level: 1},
      created_at: Time.current
    )
    sign_in(create(:user, email: User.owner_google_email, google_email: User.owner_google_email))

    get("/en/admin/activity")

    expect(response.body).to(include(I18n.t("admin.downloads", locale: :en), "file: characters · level: 1"))
  end
end
