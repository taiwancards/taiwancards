# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe Deploy::DataEdits do
  let(:root) { Dir.mktmpdir }

  after { FileUtils.remove_entry(root) }

  def git(*)
    system("git", "-C", root, "-c", "user.name=spec", "-c", "user.email=spec@example.test", *, exception: true)
  end

  def write(name, text) = File.write(File.join(root, name), text)

  before do
    git("init", "--quiet")
    write("glosses.json", %({\n  "學校": "school",\n  "老師": "teacher"\n}\n))
    git("add", "-A")
    git("commit", "--quiet", "-m", "first")
  end

  it "knows the entries and the values edited since a revision, committed or not" do
    first = described_class.new(root:).revision
    write("glosses.json", %({\n  "學校": "school; \\"campus\\"",\n  "老師": "teacher"\n}\n))
    git("commit", "--quiet", "-am", "second")
    write("words.csv", "書,A1\n")
    git("add", "-A")

    edits = described_class.new(root:).since(first)

    expect(edits.cover?("學校")).to(be(true))
    expect(edits.cover?("other", ["School; \"campus\" "])).to(be(true))
    expect(edits.cover?("書")).to(be(true))
    expect(edits.cover?("老師", ["teacher"])).to(be(false))
  end

  it "reads the phrases of a lesson through its markup" do
    first = described_class.new(root:).revision
    write("lesson.json", %({"html": "<ul><li><span>試</span><span>考試</span> — to try</li></ul>"}\n))
    git("add", "-A")

    edits = described_class.new(root:).since(first)

    expect(edits.cover?("試考試")).to(be(true))
    expect(edits.cover?("考試")).to(be(false))
  end

  it "has nothing to compare with without a revision, with an unknown one or outside a repository" do
    expect(described_class.new(root:).since(nil)).to(be_nil)
    expect(described_class.new(root:).since("0" * 40)).to(be_nil)
    Dir.mktmpdir { |dir| expect(described_class.new(root: dir).revision).to(be_nil) }
  end
end
