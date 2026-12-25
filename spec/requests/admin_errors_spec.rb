# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin error log" do
  let!(:error) do
    SolidErrors::Subscriber.new.report(
      ArgumentError.new("broken page"),
      handled: false,
      severity: :error,
      context: {controller: "dict"}
    )
    SolidErrors::Error.last
  end

  it "shows the recorded errors to the administrator" do
    sign_in(create(:user, :admin))

    raw_get("/admin/errors")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("broken page"))

    raw_get("/admin/errors/#{error.id}")
    expect(response).to(have_http_status(:ok))
  end

  it "does not exist for a learner" do
    sign_in(create(:user))

    raw_get("/admin/errors")

    expect(response).to(have_http_status(:not_found))
  end

  it "does not exist for a guest", :no_auth do
    raw_get("/admin/errors")

    expect(response).to(have_http_status(:not_found))
  end

  it "has every table and column the gem reads" do
    expect(SolidErrors).to(be_migrated)
  end
end
