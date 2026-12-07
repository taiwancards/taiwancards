# frozen_string_literal: true

require "rails_helper"

RSpec.describe Google::GrantRevocation do
  let(:revocations) { [] }

  def answer(&block)
    @answer = block
  end

  before do
    allow(described_class).to(receive(:call).and_call_original)
    answer { instance_double(Net::HTTPOK, code: "200", body: "{}") }
    allow_any_instance_of(Net::HTTP).to(receive(:request)) do |http, req|
      revocations <<
        {host: http.address, timeout: http.read_timeout, path: req.path, body: URI.decode_www_form(req.body).to_h}
      @answer.call
    end
  end

  it "withdraws the grant with the refresh token when an account is deleted" do
    user = create(:user, google_refresh_token: "refresh-secret", google_access_token: "access-secret")

    user.destroy!

    expect(revocations.sole).to(
      include(host: "oauth2.googleapis.com", path: "/revoke", body: {"token" => "refresh-secret"})
    )
    expect(revocations.sole[:timeout]).to(be <= 5)
  end

  it "falls back to the access token when there is no refresh token" do
    user = create(:user, google_refresh_token: nil, google_access_token: "access-secret")

    user.destroy!

    expect(revocations.sole[:body]).to(eq("token" => "access-secret"))
  end

  it "calls nobody when the account holds no token" do
    user = create(:user, google_refresh_token: nil, google_access_token: nil)

    user.destroy!

    expect(revocations).to(be_empty)
    expect(User.find_by(id: user.id)).to(be_nil)
  end

  it "deletes the account when Google refuses" do
    answer { instance_double(Net::HTTPBadRequest, code: "400", body: {error: "invalid_token"}.to_json) }
    user = create(:user, google_refresh_token: "refresh-secret")
    logged = []
    allow(Rails.logger).to(receive(:warn)) { |line| logged << line }

    expect { user.destroy! }.not_to(raise_error)

    expect(User.find_by(id: user.id)).to(be_nil)
    expect(logged.join).to(include("400"))
    expect(logged.join).not_to(include("refresh-secret"))
  end

  it "deletes the account when Google cannot be reached in time" do
    answer { raise Net::OpenTimeout }
    user = create(:user, google_refresh_token: "refresh-secret")

    expect { user.destroy! }.not_to(raise_error)

    expect(User.find_by(id: user.id)).to(be_nil)
  end

  it "withdraws the grant when the learner deletes the account", type: :request do
    user = sign_in(create(:user))

    delete(profile_account_path)

    expect(response).to(redirect_to(root_path))
    expect(User.find_by(id: user.id)).to(be_nil)
    expect(revocations.sole[:body]).to(eq("token" => "refresh-token"))
  end

  it "withdraws the grant when the admin deletes the account", type: :request do
    victim = create(:user, google_refresh_token: "victim-refresh")
    sign_in(create(:user, :admin))
    revocations.clear

    delete(admin_user_path(victim))

    expect(User.find_by(id: victim.id)).to(be_nil)
    expect(revocations.sole[:body]).to(eq("token" => "victim-refresh"))
  end
end
