# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Research annotation", :no_auth do
  let(:verified) { [] }

  def turnstile_says(success, hostname: "example.com")
    allow_any_instance_of(Net::HTTP).to(receive(:request)) do |_, req|
      verified << URI.decode_www_form(req.body).to_h
      instance_double(Net::HTTPOK, code: "200", body: {"success" => success, "hostname" => hostname}.to_json)
    end
  end

  def json(method, path, body = nil)
    public_send(
      method,
      path,
      params: body&.to_json,
      headers: {"CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json"}
    )
  end

  def body = JSON.parse(response.body)

  before { use_research_items(origin: 40, web: 40) }

  describe "the page" do
    it "answers on its bare address with no locale redirect, no cookie and no index" do
      get("/research_tw", headers: {"Accept-Language" => "ru"})

      expect(response).to(have_http_status(:ok))
      expect(response.headers["Set-Cookie"]).to(be_blank)
      expect(response.headers["Cache-Control"]).to(eq("no-store"))
      expect(response.body).to(include("lang=\"zh-Hant-TW\"", "<meta content=\"noindex\" name=\"robots\""))
      expect(response.body).to(include("這句話，像臺灣人寫的嗎？", Research::Turnstile::TEST_SITE_KEY))
      expect(response.body).to(
        include(
          "看一句，憑第一感覺點一下就好。沒有標準答案，不用想太久。",
          "回答是匿名的，不用註冊。最後可以留名字跟 Email（選填），會跟回答分開存。",
          "href=\"mailto:hi@dpat.in\"",
          "國小到高中主要在哪裡讀？",
          "臺東縣",
          "想列入致謝名單，或收到研究結果嗎？（選填）",
          "data-research-edition-value=\"tw\""
        )
      )
      expect(response.body).to(
        match(/data-research-target="annotate".*?<h1[^>]*>這句話，像臺灣人寫的嗎？/m)
      )
      expect(
        response.body.scan(/<button[^>]*data-verdict[^>]*><span[^>]*>[^<]+<\/span><span[^>]*>臺灣人寫的</).size
      )
        .to(eq(4))
      expect(response.body).not_to(include("csrf-token", "zh-Hans-CN", "大陆"))
      expect(response.body).to(
        include(
          "data-research-participants-url-value=\"/research_tw/participants\"",
          "data-research-batch-url-value=\"/research_tw/batch\"",
          "data-research-ratings-url-value=\"/research_tw/ratings\""
        )
      )
    end

    it "lets the Turnstile widget load and keeps the nonce" do
      get("/research_tw")

      policy = response.headers["Content-Security-Policy"]
      expect(policy).to(match(%r{script-src 'self' https://challenges\.cloudflare\.com 'nonce-[^']+'}))
      expect(policy).to(include("frame-src 'self' https://challenges.cloudflare.com"))
    end

    it "keeps the rest of the app under the stricter policy" do
      get(login_path)

      expect(response.headers["Content-Security-Policy"]).not_to(include("challenges.cloudflare.com"))
    end

    it "stays unprefixed for a signed-in reader with another language" do
      sign_in(create(:user, locale: "de"))

      get("/research_tw")

      expect(response).to(have_http_status(:ok))
      expect(Locales.prefixable?("/research_tw")).to(be(false))
      expect(Locales.prefixable?("/research_tw/batch?token=x")).to(be(false))
    end

    it "says it is paused when production has no keys, and refuses the endpoints" do
      allow(Research::Turnstile).to(receive_messages(site_key: nil, secret_key: nil))

      get("/research_tw")
      expect(response.body).to(include("問卷暫停中，晚點再來喔"))
      expect(response.body).not_to(include("data-controller=\"research\""))

      json(:post, "/research_tw/participants", {turnstile: "x"})
      expect(response).to(have_http_status(:service_unavailable))
    end

    it "is kept out of search engines in robots.txt" do
      robots = Rails.public_path.join("robots.txt").read

      expect(robots).to(include("Disallow: /research_tw\n", "Disallow: /research_cn\n"))
      expect(robots).not_to(match(%r{Disallow: /research$}))
    end

    it "has no page or endpoint without an edition" do
      expect(Rails.application.routes.routes.map { |route| route.path.spec.to_s }.grep(%r{\A/research(?!_:edition)}))
        .to(be_empty)
      expect { Rails.application.routes.recognize_path("/research") }.to(raise_error(ActionController::RoutingError))
      expect { Rails.application.routes.recognize_path("/research_hk") }.to(
        raise_error(ActionController::RoutingError)
      )
      expect(Locales.prefixable?("/research")).to(be(true))
    end
  end

  describe "the Mainland edition" do
    it "speaks Simplified Mainland Chinese with its own questions and endpoints" do
      get("/research_cn", headers: {"Accept-Language" => "en"})

      expect(response).to(have_http_status(:ok))
      expect(response.headers["Set-Cookie"]).to(be_blank)
      expect(response.body).to(include("<html lang=\"zh-Hans-CN\">"))
      expect(response.body).to(match(/<p [^>]*data-sentence[^>]*lang="zh-Hans-CN"/))
      expect(response.body).to(
        include(
          "这句话像大陆人写的吗？",
          "看一句，凭第一感觉点一下就行。没有标准答案，不用多想。",
          "小学到高中主要在哪里上的学？",
          "新疆维吾尔自治区",
          "港澳台",
          "在大陆以外生活过多久？",
          "平时会看台湾的电视剧、综艺或者视频吗？",
          "有点像",
          "想出现在致谢名单里，或者收到研究结果吗？（选填）",
          "data-research-participants-url-value=\"/research_cn/participants\"",
          "data-research-edition-value=\"cn\"",
          "zh-cn"
        )
      )
      expect(response.body).to(match(/data-research-target="annotate".*?<h1[^>]*>这句话像大陆人写的吗？/m))
      expect(
        response.body.scan(/<button[^>]*data-verdict[^>]*><span[^>]*>[^<]+<\/span><span[^>]*>大陆人写的</).size
      )
        .to(eq(4))
      expect(response.body).not_to(include("zh-Hant-TW", "臺北市", "在中國住過多久", "小紅書"))
      expect(Locales.prefixable?("/research_cn")).to(be(false))
    end

    it "joins a Mainland participant and keeps only Mainland questions" do
      turnstile_says(true)

      json(
        :post,
        "/research_cn/participants",
        {
          turnstile: "t",
          consent: true,
          background: {age: "18-24", grew_up: "广东省", outside_stay: "1-3", china_stay: "never"}
        }
      )

      expect(response).to(have_http_status(:created))
      expect(ResearchParticipant.sole).to(
        have_attributes(
          edition: "cn",
          background: {"age" => "18-24", "grew_up" => "广东省", "outside_stay" => "1-3"}
        )
      )
    end

    it "refuses a Taiwan county as a Mainland school province" do
      participant = create(:research_participant, :mainland)

      json(
        :patch,
        "/research_cn/participants/#{participant.token}",
        {background: {grew_up: "臺北市", taiwan_media: "often"}}
      )

      expect(participant.reload.background).to(include("grew_up" => "四川省", "taiwan_media" => "often"))
    end

    it "deals each Mainland group its quota plus two checks in Simplified script" do
      participant = create(:research_participant, :mainland)

      get("/research_cn/batch", params: {token: participant.token})

      keys = body["items"].map { |item| item["key"] }
      expect(keys.length).to(eq(30))
      expect(keys.map { |key| key.sub(/-\d+\z/, "") }.tally).to(
        eq(
          "tw_lost" => 7,
          "tw_kept" => 4,
          "tw_k2" => 4,
          "leak_k3" => 5,
          "leak_k2" => 4,
          "origin_tw" => 2,
          "origin_cn" => 2,
          "check-tw" => 1,
          "check-cn" => 1
        )
      )
      expect(body["items"].map { |item| item["text"] }.join).to(include("这是"))
      expect(body["items"].map { |item| item["text"] }.join).not_to(include("這是"))
    end

    it "keeps each token inside its own edition" do
      taiwan = create(:research_participant)
      mainland = create(:research_participant, :mainland)

      get("/research_cn/batch", params: {token: taiwan.token})
      expect(response).to(have_http_status(:not_found))

      get("/research_tw/batch", params: {token: mainland.token})
      expect(response).to(have_http_status(:not_found))

      json(:put, "/research_tw/ratings", {token: mainland.token, key: "o0001", verdict: 4, batch: 1})
      expect(response).to(have_http_status(:not_found))

      json(:patch, "/research_tw/participants/#{mainland.token}", {comment: "x"})
      expect(response).to(have_http_status(:not_found))

      json(:post, "/research_tw/participants/#{mainland.token}/finish", {batch: 1})
      expect(response).to(have_http_status(:not_found))
      expect(mainland.reload).to(have_attributes(comment: nil, batches_done: 0))
      expect(ResearchRating.count).to(eq(0))
    end

    it "rates a sentence of the Mainland set" do
      participant = create(:research_participant, :mainland)

      json(:put, "/research_cn/ratings", {token: participant.token, key: "tw_kept-3", verdict: 2})

      expect(response).to(have_http_status(:no_content))
      expect(ResearchRating.sole).to(have_attributes(item_key: "tw_kept-3", verdict: 2))
    end

    it "still asks Turnstile before anyone joins" do
      turnstile_says(false)

      expect { json(:post, "/research_cn/participants", {turnstile: "bad", consent: true}) }.not_to(
        change(ResearchParticipant, :count)
      )
      expect(response).to(have_http_status(:unprocessable_content))

      expect { json(:post, "/research_cn/participants", {}) }.not_to(change(ResearchParticipant, :count))
      expect(response).to(have_http_status(:unprocessable_content))
    end
  end

  describe "joining" do
    it "creates a participant with the consent once Turnstile vouches for the visitor" do
      turnstile_says(true)

      expect { json(:post, "/research_tw/participants", {turnstile: "t", background: {age: "30-34"}}) }.not_to(
        change(ResearchParticipant, :count)
      )
      expect(response).to(have_http_status(:unprocessable_content))

      expect {
        json(
          :post,
          "/research_tw/participants",
          {turnstile: "XXXX.DUMMY.TOKEN.XXXX", consent: true, background: {age: "30-34", ip: "1.2.3.4"}}
        )
      }
        .to(change(ResearchParticipant, :count).by(1))

      expect(response).to(have_http_status(:created))
      expect(response.headers["Set-Cookie"]).to(be_blank)
      expect(ResearchParticipant.sole).to(have_attributes(token: body["token"], background: {"age" => "30-34"}))
      expect(ResearchParticipant.sole.consented_at).to(be_present)
      expect(verified.sole).to(
        eq("secret" => Research::Turnstile::TEST_SECRET_KEY, "response" => "XXXX.DUMMY.TOKEN.XXXX")
      )
    end

    it "keeps a valid recruitment code and drops anything else" do
      turnstile_says(true)

      json(:post, "/research_tw/participants", {turnstile: "t", consent: true, source: "line_group-2"})
      json(:post, "/research_tw/participants", {turnstile: "t", consent: true, source: "bad code!"})
      json(:post, "/research_tw/participants", {turnstile: "t", consent: true, source: "x" * 33})
      json(:post, "/research_tw/participants", {turnstile: "t", consent: true})

      expect(ResearchParticipant.order(:id).pluck(:source_code)).to(eq(["line_group-2", nil, nil, nil]))
    end

    it "turns the visitor away when Turnstile does not" do
      turnstile_says(false)

      expect { json(:post, "/research_tw/participants", {turnstile: "bad", consent: true}) }.not_to(
        change(ResearchParticipant, :count)
      )
      expect(response).to(have_http_status(:unprocessable_content))
    end

    it "turns away a token solved for another host" do
      allow(Research::Turnstile).to(receive(:secret_key).and_return("real-secret"))
      turnstile_says(true, hostname: "elsewhere.example")

      json(:post, "/research_tw/participants", {turnstile: "token", consent: true})

      expect(response).to(have_http_status(:unprocessable_content))
    end

    it "is rate limited" do
      allow(Research::ParticipantsController.cache_store).to(receive(:increment).and_return(1_000))

      expect { json(:post, "/research_tw/participants", {turnstile: "x", consent: true}) }.not_to(
        change(ResearchParticipant, :count)
      )
      expect(response).to(have_http_status(:too_many_requests))
    end
  end

  describe "answering the background questions" do
    let(:participant) { create(:research_participant) }

    it "keeps whitelisted answers and drops the rest" do
      json(
        :patch,
        "/research_tw/participants/#{participant.token}",
        {background: {gender: "female", lives_in: "abroad", age: "99", phone: "0912"}}
      )

      expect(response).to(have_http_status(:no_content))
      expect(participant.reload.background).to(
        eq(
          "age" => "25-29",
          "grew_up" => "臺北市",
          "china_stay" => "never",
          "gender" => "female",
          "lives_in" => "abroad"
        )
      )
    end

    it "takes back an answer sent as null" do
      json(:patch, "/research_tw/participants/#{participant.token}", {background: {china_stay: nil}})

      expect(participant.reload.background).not_to(have_key("china_stay"))
    end

    it "keeps a closing comment" do
      json(:patch, "/research_tw/participants/#{participant.token}", {comment: "很好玩！"})

      expect(participant.reload.comment).to(eq("很好玩！"))
    end

    it "does not know a token it never gave out" do
      json(:patch, "/research_tw/participants/nope1234", {comment: "x"})

      expect(response).to(have_http_status(:not_found))
    end

    it "does not know a token it never gave out even when nothing is sent" do
      json(:patch, "/research_tw/participants/nope1234", {})

      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "batches" do
    let(:participant) { create(:research_participant) }

    it "deals thirty sentences with two checks and no hidden answers" do
      get("/research_tw/batch", params: {token: participant.token})

      expect(response).to(have_http_status(:ok))
      expect(body["batch"]).to(eq(1))
      expect(body["items"].length).to(eq(30))
      expect(body["items"].map(&:keys).uniq).to(eq([%w[key text]]))
      expect(body["items"].count { |item| item["key"].start_with?("check-") }).to(eq(2))
      expect(body["items"].first(5).map { |item| item["key"] }.grep(/\Acheck-/)).to(be_empty)
      expect(body["items"].map { |item| item["key"][0] }.tally).to(eq("o" => 4, "w" => 24, "c" => 2))
      expect(response.body).not_to(include("expect", "truth", "origin", "\"set\""))
      expect(response.headers["Cache-Control"]).to(eq("no-store"))
      expect(response.headers["Set-Cookie"]).to(be_blank)
    end

    it "skips what the participant already rated when dealt again" do
      get("/research_tw/batch", params: {token: participant.token})
      first = body["items"].map { |item| item["key"] }.grep_v(/\Acheck-/)
      first.each { |key| json(:put, "/research_tw/ratings", {token: participant.token, key:, verdict: 4, batch: 1}) }

      get("/research_tw/batch", params: {token: participant.token})

      expect(body["items"].map { |item| item["key"] } & first).to(be_empty)
    end

    it "deals in the participant's age group order" do
      young = create(:research_participant, background: {"age" => "18-24"})
      (1..38).each { |n| create(:research_rating, participant: young, item_key: format("o%04d", n)) }

      get("/research_tw/batch", params: {token: participant.token})

      expect(body["items"].map { |item| item["key"] }).to(include("o0039", "o0040"))
    end

    it "deals nothing before consent" do
      fresh = create(:research_participant, consented_at: nil)

      get("/research_tw/batch", params: {token: fresh.token})

      expect(response).to(have_http_status(:forbidden))
    end

    it "refuses minors and strangers" do
      minor = create(:research_participant, background: {"age" => "under18"})

      get("/research_tw/batch", params: {token: minor.token})
      expect(response).to(have_http_status(:forbidden))

      get("/research_tw/batch", params: {token: "unknown"})
      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "ratings" do
    let(:participant) { create(:research_participant) }

    def rate(**fields) = json(
      :put,
      "/research_tw/ratings",
      {token: participant.token, key: "o0003", batch: 1, **fields}
    )

    it "stores a rating, updates it in place, clears it, and repeats harmlessly" do
      rate(verdict: 2, note: "第一個字怪", elapsed_ms: 2400)
      expect(response).to(have_http_status(:no_content))
      expect(response.headers["Set-Cookie"]).to(be_blank)

      rate(verdict: 2, note: "第一個字怪", elapsed_ms: 2400)
      expect(ResearchRating.sole).to(
        have_attributes(
          item_key: "o0003",
          verdict: 2,
          note: "第一個字怪",
          elapsed_ms: 2400,
          batch: 1
        )
      )

      rate(verdict: nil, note: "")
      expect(ResearchRating.sole).to(have_attributes(verdict: nil, note: nil))
    end

    it "accepts the checks as items" do
      json(:put, "/research_tw/ratings", {token: participant.token, key: "check-cn-2", verdict: 1, batch: 1})

      expect(ResearchRating.sole.item_key).to(eq("check-cn-2"))
    end

    it "refuses unknown sentences, impossible verdicts and unknown tokens" do
      json(:put, "/research_tw/ratings", {token: participant.token, key: "o9999", verdict: 1})
      expect(response).to(have_http_status(:unprocessable_content))

      rate(verdict: 7)
      expect(response).to(have_http_status(:unprocessable_content))

      json(:put, "/research_tw/ratings", {token: "nobody", key: "o0003", verdict: 1})
      expect(response).to(have_http_status(:not_found))

      expect(ResearchRating.count).to(eq(0))
    end

    it "is rate limited generously" do
      allow(Research::RatingsController.cache_store).to(receive(:increment).and_return(1_201))

      rate(verdict: 4)

      expect(response).to(have_http_status(:too_many_requests))
    end
  end

  describe "finishing a batch" do
    let(:participant) { create(:research_participant) }

    it "counts the batch once however often the browser repeats it" do
      3.times { json(:post, "/research_tw/participants/#{participant.token}/finish", {batch: 1}) }

      expect(response).to(have_http_status(:ok))
      expect(body).to(eq("batches_done" => 1))
      expect(participant.reload.batches_done).to(eq(1))

      get("/research_tw/batch", params: {token: participant.token})
      expect(body["batch"]).to(eq(2))
    end

    it "does not know a token it never gave out" do
      json(:post, "/research_tw/participants/unknown/finish", {batch: 1})

      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "leaving a name or an e-mail" do
    let(:participant) { create(:research_participant, batches_done: 1) }

    def leave(who = participant, edition: "tw", **contact) = json(
      :post,
      "/research_#{edition}/participants/#{who.token}/contact",
      {contact:}
    )

    it "keeps the contact apart from the participant, once, with only the day it came" do
      travel_to(Time.zone.local(2026, 12, 20, 15, 30)) do
        leave(name: "  林 小明 ", email: "ming@example.com", credit: true, results: true)
      end

      expect(response).to(have_http_status(:created))
      expect(ResearchContact.sole).to(
        have_attributes(
          name: "林 小明",
          email: "ming@example.com",
          credit: true,
          results: true,
          edition: "tw",
          created_on: Date.new(2026, 12, 20)
        )
      )
      expect(participant.reload.contact_left).to(be(true))
      expect(ResearchContact.column_names).to(
        contain_exactly("id", "name", "email", "credit", "results", "edition", "created_on")
      )
      expect(ResearchContact.columns_hash["id"].type).to(eq(:uuid))

      leave(name: "又一次", credit: true)

      expect(response).to(have_http_status(:conflict))
      expect(ResearchContact.count).to(eq(1))
    end

    it "keeps only what the ticked boxes need" do
      leave(name: "小明", email: "ming@example.com", credit: false, results: true)

      expect(ResearchContact.sole).to(have_attributes(name: nil, email: "ming@example.com"))
    end

    it "refuses a contact that asks for nothing, a credit with no name or results with no valid address" do
      leave(name: "小明", email: "ming@example.com", credit: false, results: false)
      expect(response).to(have_http_status(:unprocessable_content))
      expect(body["errors"]).to(eq(["base"]))

      leave(name: " ", credit: true)
      expect(body["errors"]).to(eq(["name"]))

      leave(email: "not-an-address", results: true)
      expect(body["errors"]).to(eq(["email"]))

      leave(name: "名" * 101, credit: true)
      expect(response).to(have_http_status(:unprocessable_content))

      leave(name: "小明", credit: "true")
      expect(response).to(have_http_status(:unprocessable_content))

      expect(ResearchContact.count).to(eq(0))
      expect(participant.reload.contact_left).to(be(false))
    end

    it "waits until the participant has finished a batch" do
      leave(create(:research_participant), name: "小明", credit: true)

      expect(response).to(have_http_status(:forbidden))
      expect(ResearchContact.count).to(eq(0))
    end

    it "does not know a stranger's token or a token from the other edition" do
      json(:post, "/research_tw/participants/unknown1/contact", {contact: {name: "小明", credit: true}})
      expect(response).to(have_http_status(:not_found))

      leave(edition: "cn", name: "小明", credit: true)
      expect(response).to(have_http_status(:not_found))
      expect(ResearchContact.count).to(eq(0))
    end

    it "files a Mainland contact under its edition" do
      mainland = create(:research_participant, :mainland, batches_done: 2)

      leave(mainland, edition: "cn", email: "li@example.cn", results: true)

      expect(ResearchContact.sole).to(have_attributes(edition: "cn", email: "li@example.cn", name: nil))
    end

    it "never writes the name or the address to the log" do
      filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

      expect(filter.filter("contact" => {"name" => "林小明", "email" => "ming@example.com", "credit" => true})).to(
        eq("contact" => {"name" => "[FILTERED]", "email" => "[FILTERED]", "credit" => true})
      )
    end

    it "is rate limited" do
      allow(Research::ContactsController.cache_store).to(receive(:increment).and_return(31))

      leave(name: "小明", credit: true)

      expect(response).to(have_http_status(:too_many_requests))
    end
  end
end
