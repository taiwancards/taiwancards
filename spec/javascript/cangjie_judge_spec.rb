# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The judge of typed Cangjie codes" do
  let(:module_path) { Rails.root.join("app/javascript/lib/cangjie_judge.js").to_s }
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }
  let(:entry) {
    {
      codes: %w[mnr mnrr],
      mates: %w[可 丙],
      rule: "cut",
      not: {code: "mrn", text: "the wrapper first"},
      parts: [
        {role: "head", name: "bar"},
        {role: "head", name: "hook"},
        {role: "body", name: "mouth"}
      ]
    }
  }

  def evaluate(expression, row = entry)
    skip("bun is not installed") unless bun
    script = <<~JS
      import { Attempt, litParts, mistake } from #{module_path.to_json};
      const entry = #{row.to_json};
      const pairs = [{ keys: ["r", "w"], text: "look inside" }];
      const attempt = (char = "可") => new Attempt(char, entry, pairs);
      const type = (tried, code) => { [...code].forEach((key) => tried.press(key)); return tried.commit(); };
      console.log(JSON.stringify(#{expression} ?? null));
    JS
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  def kind_of(code, row = entry) = evaluate("mistake(entry, #{code.to_json}, pairs).kind", row)

  it "lights the parts typed in the right order" do
    expect(evaluate("['', 'm', 'mn', 'mr'].map((code) => litParts(entry, code))")).to(eq([0, 1, 2, 1]))
  end

  it "accepts every code of the character" do
    expect(evaluate("['mnr', 'mnrr'].map((code) => type(attempt(), code).status)")).to(eq(%w[right right]))
  end

  it "judges nothing without keys" do
    expect(evaluate("attempt().commit()")).to(be_nil)
  end

  it "names the kind of a mistake" do
    expect(kind_of("mrn")).to(eq("trap"))
    expect(kind_of("mnw")).to(eq("lookalike"))
    expect(kind_of("nmr")).to(eq("order"))
    expect(kind_of("mmnr")).to(eq("long_head"))
    expect(kind_of("mnrm")).to(eq("long_body"))
    expect(kind_of("mr")).to(eq("short"))
    expect(kind_of("abc")).to(eq("other"))
  end

  it "knows a key's own character, a fixed pair and an uncut character" do
    expect(kind_of("mm", {codes: ["m"], rule: "letter"})).to(eq("letter"))
    expect(kind_of("oaan", {codes: ["oan"], rule: "pair"})).to(eq("pair"))
    expect(kind_of("hqmm", {codes: ["hqm"], rule: "whole", parts: [{role: "whole"}]})).to(eq("long_whole"))
  end

  it "names the piece that is missing" do
    expect(evaluate("mistake(entry, 'mr', pairs).name")).to(eq("hook"))
  end

  it "names neither head nor body before the lesson that teaches them" do
    plain = entry.merge(parts: entry[:parts].map { |part| part.except(:role) })

    expect(evaluate("mistake(entry, 'mnrr')?.kind", entry.merge(codes: %w[mnr]))).to(eq("long_body"))
    expect(evaluate("mistake(entry, 'mnrr')?.kind", plain.merge(codes: %w[mnr]))).to(eq("other"))
  end

  it "helps one step further after each miss and at once when nothing explains the mistake" do
    steps = "(() => { const tried = attempt(); return ['mr', 'mr', 'mr', 'mr'].map((code) => { type(tried, code); return tried.step; }); })()"

    expect(evaluate(steps)).to(eq([1, 2, 3, 3]))
    expect(evaluate("(() => { const tried = attempt(); type(tried, 'abc'); return tried.step; })()")).to(eq(2))
  end

  it "takes the first candidate with Space and the others with a digit" do
    outcome = "(() => { const tried = attempt('丙'); const first = type(tried, 'mnr'); return [first, tried.commit(1).status]; })()"

    expect(evaluate(outcome)).to(eq([{"status" => "other", "char" => "可", "place" => 2}, "right"]))
  end
end
