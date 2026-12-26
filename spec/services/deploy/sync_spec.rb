# frozen_string_literal: true

require "rails_helper"
require "rake"

RSpec.describe Deploy::Sync do
  let(:io) { StringIO.new }

  before do
    allow(MaintenanceWindow).to(receive(:open!))
    allow(Deploy::DerivedCaches).to(receive_messages(refresh: nil, edge_configured?: false, purge_edge: nil))
    stub_const("Deploy::SyncSteps::STEPS", [])
  end

  it "runs every always-step, then drops and re-warms the derived caches" do
    stub_const("Deploy::SyncSteps::ALWAYS", {"probe" => -> { :ran }, "quiet" => -> { :skipped }})

    report = described_class.new(scope: nil, io:).call

    expect(report.ran).to(eq(%w[probe derived_caches]))
    expect(report.skipped).to(eq(["quiet"]))
    expect(Deploy::DerivedCaches).to(have_received(:refresh))
  end

  it "leaves the caches alone when only warming steps ran" do
    stub_const("Deploy::SyncSteps::ALWAYS", {"landing_counts" => -> { :ran }})

    report = described_class.new(scope: nil, io:).call

    expect(report.skipped).to(include("derived_caches"))
    expect(Deploy::DerivedCaches).not_to(have_received(:refresh))
  end

  it "skips account steps and the cache work under the content scope" do
    stub_const("Deploy::SyncSteps::ALWAYS", {"google_scopes" => -> { raise "must not run" }, "probe" => -> { :ran }})

    report = described_class.new(scope: "content", io:).call

    expect(report.ran).to(eq(%w[probe]))
    expect(report.skipped).to(
      eq(["google_scopes (account)", "derived_caches (content scope)"])
    )
    expect(Deploy::DerivedCaches).not_to(have_received(:refresh))
  end

  it "records a failing step and carries on" do
    stub_const("Deploy::SyncSteps::ALWAYS", {"broken" => -> { raise ArgumentError, "boom" }, "probe" => -> { :ran }})
    expect_any_instance_of(described_class).to(
      receive(:warn).with(/deploy:sync step broken failed: ArgumentError: boom/)
    )

    report = described_class.new(scope: nil, io:).call

    expect(report.failed).to(eq(["broken (ArgumentError)"]))
    expect(report.ran).to(include("probe"))
    expect(report.to_s).to(include("FAILED [broken (ArgumentError)]"))
  end

  it "leaves the edge to the new release, since the old one still answers while this runs" do
    stub_const("Deploy::SyncSteps::ALWAYS", {"probe" => -> { :ran }})
    allow(Deploy::DerivedCaches).to(receive(:edge_configured?).and_return(true))

    report = described_class.new(scope: nil, io:).call

    expect(report.ran).not_to(include("edge_purge"))
    expect(Deploy::DerivedCaches).not_to(have_received(:purge_edge))
  end

  context("with a chain of steps that write the same words") do
    let(:invoked) { [] }

    before do
      stub_const("Deploy::SyncSteps::ALWAYS", {})
      stub_const("Deploy::SyncSteps::CHAIN", %w[first second third])
      steps = %w[first second other third].map { |name|
        instance_double(Deploy::SyncSteps::Step, name:, task: name, sources: [], code_paths: [], absent?: false)
      }
      stub_const("Deploy::SyncSteps::STEPS", steps)
      allow(Rake::Task).to(receive(:[]) { |name| double(invoke: invoked << name) })
      described_class.new(scope: "content", io:).call
      invoked.clear
    end

    it "repeats every later step after one that ran, and no other" do
      Deploy::SyncGuard.forget(%w[second])

      expect(described_class.new(scope: "content", io:).call.ran).to(eq(%w[second third]))
      expect(invoked).to(eq(%w[second third]))
      expect(described_class.new(scope: "content", io:).call.ran).to(be_empty)
    end

    it "still repeats the later steps on the next run when one of them failed" do
      Deploy::SyncGuard.forget(%w[first])
      allow(Rake::Task).to(
        receive(:[]) { |name|
          raise(ArgumentError, "boom") if name == "third"

          double(invoke: nil)
        }
      )
      sync = described_class.new(scope: "content", io:)
      allow(sync).to(receive(:warn))
      sync.call
      allow(Rake::Task).to(receive(:[]).and_return(double(invoke: nil)))

      expect(described_class.new(scope: "content", io:).call.ran).to(eq(%w[third]))
    end
  end
end
