# frozen_string_literal: true

require "rails_helper"

RSpec.describe Render::Rollout do
  let(:api) { instance_double(Render::Api, deploy!: {"id" => "dep-1", "status" => "created"}) }
  let(:io) { StringIO.new }
  let(:rollout) { described_class.new(api:, io:, pause: 0) }

  def answers(*statuses) = allow(api).to(receive(:deploy).and_return(*statuses.map { |status| {"status" => status} }))

  it "waits until the new version is live and says each stage once" do
    answers("build_in_progress", "build_in_progress", "pre_deploy_in_progress", "live")

    expect(rollout.call).to(eq("live"))
    expect(io.string.lines.map(&:strip)).to(
      eq(
        [
          "release: dep-1 created",
          "release: dep-1 build in progress",
          "release: dep-1 pre deploy in progress",
          "release: dep-1 live"
        ]
      )
    )
  end

  it "stops when Render gives the release up" do
    answers("build_in_progress", "pre_deploy_failed")

    expect { rollout.call }.to(raise_error(described_class::Stopped, /pre_deploy_failed.*previous version stays live/))
  end

  it "survives a lost connection while it waits" do
    calls = 0
    allow(api).to(receive(:deploy)) do
      calls += 1
      raise Errno::ECONNRESET if calls == 1

      {"status" => "live"}
    end

    expect(rollout.call).to(eq("live"))
  end
end
