# frozen_string_literal: true

require "rails_helper"

RSpec.describe AppRelease do
  before { described_class.forget! }
  after { described_class.forget! }

  it "prefers the stamp the build wrote, so the pre-deploy step and the web process agree" do
    allow(described_class).to(receive(:stamped).and_return("e8ecf1a-20261201093000"))

    expect(described_class.id).to(eq("e8ecf1a-20261201093000"))
  end

  it "falls back to the commit Render reports, then to a fixed local name" do
    allow(described_class).to(receive(:stamped).and_return(nil))
    allow(ENV).to(receive(:[]).and_call_original)
    allow(ENV).to(receive(:[]).with("RENDER_GIT_COMMIT").and_return("e8ecf1a"))

    expect(described_class.id).to(eq("e8ecf1a"))

    described_class.forget!
    allow(ENV).to(receive(:[]).with("RENDER_GIT_COMMIT").and_return(nil))

    expect(described_class.id).to(eq(AppRelease::LOCAL))
  end
end
