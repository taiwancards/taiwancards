import { cutGroups, drawGlyph, litGroups } from "lib/cangjie_glyph";
import { Attempt, litParts } from "lib/cangjie_judge";
import { isMark } from "lib/cangjie_keys";

const CLOSING = "，。？！、」";

export function element(tag, css = "", content = "") {
  const node = document.createElement(tag);
  node.className = css;
  node.append(...[content].flat());
  return node;
}

function html(tag, css, source) {
  const node = element(tag, css);
  node.innerHTML = source || "";
  return node;
}

function han(tag, css, text) {
  const node = element(tag, css, text);
  node.lang = "zh-TW";
  return node;
}

function keyChip(page, key, { tone = 0, place = 0, name = "" } = {}) {
  const chip = element("span", `cj-chip ${tone ? `cj-tone-${tone}` : ""}`, [
    han("span", "cj-chip-main", page.radical(key)),
    element("span", "cj-chip-key", key.toUpperCase()),
  ]);
  if (place) chip.prepend(element("span", "cj-chip-place", String(place)));
  if (name) chip.append(html("span", "cj-chip-name", name));
  return chip;
}

function codeRow(page, code) {
  return element("span", "inline-flex items-baseline gap-1.5", [
    han("span", "", [...code].map((key) => page.radical(key)).join("")),
    element(
      "span",
      "font-mono text-xs tracking-widest text-muted-foreground",
      code.toUpperCase(),
    ),
  ]);
}

function answerChips(page, attempt, lit) {
  const { entry, typed } = attempt;
  const answer = [...(entry.codes[0] || "")].map((key, at) => {
    const name = entry.parts?.[at]?.name;
    const chip = keyChip(page, key, { tone: at + 1, place: at + 1, name });
    if (at < lit) chip.dataset.typed = "true";
    return chip;
  });
  const rest = Array.from(typed.slice(lit), (key) => keyChip(page, key));
  return [...answer, ...rest];
}

function cutLegend(page, entry) {
  if (!entry.parts?.length) return null;
  if (!entry.strokes?.length || !entry.parts.some((part) => part.role))
    return html("p", "", entry.cut);
  if (!entry.parts.some((part) => part.role === "head"))
    return element("p", "", page.label("cut_none"));

  return element("p", "flex flex-wrap gap-x-4 gap-y-1", [
    element("span", "cj-legend cj-tone-1", `1 ${page.label("cut_head")}`),
    element("span", "cj-legend cj-tone-2", `2 ${page.label("cut_body")}`),
  ]);
}

function mistakeText(page, found) {
  if (found.html) return found.html;
  const label = page.label(`mistake_${found.kind}`, { name: found.name || "" });
  return label || page.label("mistake_other");
}

export function japanNote(page, char) {
  const note = page.entry(char).japan;
  if (!note) return null;

  const glyph = element("span", "cj-japan-glyph", note.jp);
  glyph.lang = "ja";
  const row = element("p", "", [
    element("span", "cj-japan-label", page.label("japan")),
    glyph,
    html("span", "", note.note),
  ]);
  row.dataset.char = char;
  return row;
}

function sentences(...texts) {
  return texts
    .filter(Boolean)
    .reduce((all, text) => all + (all.endsWith("。") ? "" : " ") + text);
}

function explanation(page, char, entry) {
  const nodes = [
    element("p", "flex flex-wrap items-baseline gap-x-3 gap-y-1", [
      element("span", "font-semibold text-emerald-700", "✓"),
      han("span", "text-lg font-semibold", char),
      codeRow(page, entry.codes[0]),
      ...(entry.rule ? [html("span", "cj-rule", page.rules[entry.rule])] : []),
    ]),
  ];
  if (entry.cut || entry.why)
    nodes.push(html("p", "", sentences(entry.cut, entry.why)));
  if (entry.not) {
    const row = element("p", "text-muted-foreground", [
      element("span", "font-semibold text-red-700", "✗ "),
      element("span", "sr-only", page.label("not_this")),
      codeRow(page, entry.not.code),
      " ",
    ]);
    row.append(html("span", "", entry.not.text));
    nodes.push(row);
  }
  if (entry.note) nodes.push(html("p", "text-muted-foreground", entry.note));
  return nodes;
}

function picture(entry, char, groups, rest) {
  if (entry.strokes?.length) return drawGlyph(entry.strokes, groups, { rest });
  return han("span", "cj-plain", char);
}

function helped(attempt) {
  const { entry, step, typed } = attempt;
  if (step >= 3) return litGroups(entry, 5);
  if (step === 2) return cutGroups(entry);
  return litGroups(entry, litParts(entry, typed));
}

function wrongFeedback(page, attempt, result) {
  const lead = element("p", "", [
    element("span", "font-semibold text-red-700", "✗ "),
    codeRow(page, result.typed),
    " ",
  ]);
  lead.append(html("span", "", mistakeText(page, result.mistake)));

  const nodes = [lead];
  if (attempt.step === 2) nodes.push(cutLegend(page, attempt.entry));
  if (attempt.step >= 3) nodes.push(...shownFeedback(page));
  return nodes.filter(Boolean);
}

function shownFeedback(page) {
  return [element("p", "text-muted-foreground", page.label("type_again"))];
}

function otherFeedback(page, char, result) {
  const row = element("p", "");
  row.textContent = page.label("candidate", {
    other: result.char,
    char,
    place: result.place,
  });
  return [row];
}

function typedRow(page, attempt, lit) {
  if (attempt.step >= 3) return answerChips(page, attempt, lit);
  return [...attempt.typed].map((key, at) =>
    keyChip(page, key, at < lit ? { tone: at + 1, place: at + 1 } : {}),
  );
}

class Task {
  constructor(task, desk) {
    this.task = task;
    this.desk = desk;
    this.page = desk.page;
  }

  get typing() {
    return true;
  }

  get wantsMark() {
    return false;
  }

  candidates() {
    return [];
  }

  press() {}
  erase() {}
  commit() {}
  punctuate() {}
  reveal() {}
  pick() {}
}

export class TypeTask extends Task {
  constructor(task, desk) {
    super(task, desk);
    this.entry = this.page.entry(task.char);
    this.attempt = new Attempt(task.char, this.entry, this.page.confusables);
  }

  get question() {
    return this.page.label("type_question");
  }

  get name() {
    return this.task.char;
  }

  get typed() {
    return this.attempt.typed;
  }

  render() {
    this.paint();
  }

  paint() {
    const { brisk } = this.desk;
    const groups = this.solved
      ? litGroups(this.entry, 5)
      : brisk
        ? []
        : helped(this.attempt);
    this.desk.show(
      picture(
        this.entry,
        this.task.char,
        groups,
        groups.length ? "faint" : "plain",
      ),
    );
    const lit = brisk ? 0 : litParts(this.entry, this.attempt.typed);
    this.desk.spell(
      this.solved
        ? [...(this.entry.codes[0] || "")].map((key, at) =>
            keyChip(this.page, key, { tone: at + 1, place: at + 1 }),
          )
        : typedRow(this.page, this.attempt, lit),
    );
  }

  candidates() {
    return this.solved ? [] : this.page.mates(this.attempt.typed);
  }

  press(key) {
    this.attempt.press(key);
    this.paint();
  }

  erase() {
    this.attempt.erase();
    this.paint();
  }

  reveal() {
    this.attempt.reveal();
    this.paint();
    this.desk.tell("hint", shownFeedback(this.page));
  }

  commit(index) {
    const clean = this.attempt.clean;
    const result = this.attempt.commit(index);
    if (!result) return;

    if (result.status === "other")
      return this.desk.tell(
        "hint",
        otherFeedback(this.page, this.task.char, result),
      );
    if (result.status === "wrong") {
      if (clean) this.desk.record(this.task.char, false);
      if (this.desk.brisk) return this.giveUp(result);
      this.paint();
      return this.desk.tell(
        "wrong",
        wrongFeedback(this.page, this.attempt, result),
      );
    }

    if (clean) this.desk.record(this.task.char, true);
    this.solved = true;
    this.paint();
    const onward = this.desk.swift && clean;
    const nodes = explanation(this.page, this.task.char, this.entry);
    this.desk.tell("right", onward ? nodes.slice(0, 1) : nodes);
    this.desk.settle(clean, { onward });
  }

  giveUp(result) {
    this.solved = true;
    this.paint();
    this.desk.tell("wrong", [
      element("p", "flex flex-wrap items-baseline gap-x-2", [
        element("span", "font-semibold text-red-700", "✗"),
        codeRow(this.page, result.typed),
      ]),
      element("p", "flex flex-wrap items-baseline gap-x-2", [
        element("span", "", this.page.label("code_is")),
        codeRow(this.page, this.entry.codes[0]),
      ]),
    ]);
    this.desk.settle(false);
  }
}

export class LineTask extends Task {
  constructor(task, desk) {
    super(task, desk);
    this.letters = [...task.text];
    this.at = 0;
    this.clean = true;
    this.load();
  }

  get question() {
    return this.page.label("line_question");
  }

  get name() {
    return this.task.text;
  }

  get char() {
    return this.letters[this.at];
  }

  get wantsMark() {
    return isMark(this.char);
  }

  get typed() {
    return this.attempt?.typed || "";
  }

  load() {
    this.attempt =
      this.char && !this.wantsMark
        ? new Attempt(
            this.char,
            this.page.entry(this.char),
            this.page.confusables,
          )
        : null;
  }

  render() {
    this.paint();
  }

  paint() {
    const line = han("p", "cj-line", "");
    let group = null;
    this.letters.forEach((letter, at) => {
      const state =
        at < this.at ? "cj-cell-done" : at === this.at ? "cj-cell-now" : "";
      const glued = CLOSING.includes(letter) || this.letters[at - 1] === "「";
      if (!group || !glued) {
        group = element("span", "cj-group");
        line.append(group);
      }
      group.append(element("span", `cj-cell ${state}`, letter));
    });
    const nodes = [
      line,
      html("p", "text-sm text-muted-foreground", this.task.gloss),
    ];
    if (this.attempt?.step >= 2)
      nodes.push(
        element(
          "div",
          "cj-aid",
          [
            picture(
              this.attempt.entry,
              this.char,
              helped(this.attempt),
              "faint",
            ),
            japanNote(this.page, this.char),
          ].filter(Boolean),
        ),
      );
    this.desk.show(...nodes);
    this.desk.spell(
      this.attempt
        ? typedRow(
            this.page,
            this.attempt,
            litParts(this.attempt.entry, this.attempt.typed),
          )
        : [],
    );
  }

  candidates() {
    return this.attempt ? this.page.mates(this.attempt.typed) : [];
  }

  press(key) {
    if (this.wantsMark) return this.remind();
    this.attempt?.press(key);
    this.paint();
  }

  remind() {
    this.desk.tell("hint", [
      element("p", "", this.page.label("mark_next", { mark: this.char })),
    ]);
  }

  erase() {
    this.attempt?.erase();
    this.paint();
  }

  reveal() {
    if (!this.attempt) return this.remind();
    this.clean = false;
    this.attempt.reveal();
    this.paint();
    this.desk.tell("hint", shownFeedback(this.page));
  }

  punctuate(mark) {
    if (this.typed) this.commit(0);
    if (!this.wantsMark) return;
    if (mark !== this.char) return this.remind();
    this.forward();
  }

  commit(index) {
    if (!this.attempt) return this.remind();
    const clean = this.attempt.clean;
    const result = this.attempt.commit(index);
    if (!result) return;

    if (result.status === "other")
      return this.desk.tell(
        "hint",
        otherFeedback(this.page, this.char, result),
      );
    if (result.status === "wrong") {
      if (clean) this.desk.record(this.char, false);
      this.clean = false;
      this.paint();
      this.desk.shake();
      return this.desk.tell(
        "wrong",
        wrongFeedback(this.page, this.attempt, result),
      );
    }

    if (clean) this.desk.record(this.char, true);
    this.forward();
  }

  forward() {
    this.at += 1;
    this.load();
    this.paint();
    if (this.at < this.letters.length) return this.desk.tell("hint", []);

    const row = element("p", "flex flex-wrap items-baseline gap-x-3", [
      element("span", "font-semibold text-emerald-700", "✓"),
      han("span", "text-lg font-semibold", this.task.text),
      html("span", "text-muted-foreground", this.task.gloss),
    ]);
    this.desk.tell("right", [row]);
    this.desk.settle(this.clean, { onward: true });
  }
}

export class ChooseTask extends Task {
  get typing() {
    return false;
  }

  get typed() {
    return "";
  }

  get question() {
    return this.task.question || this.page.label(`ask_${this.task.ask}`);
  }

  get name() {
    return this.task.char || "";
  }

  render() {
    this.desk.show(...this.subject());
    this.desk.spell([]);
    this.desk.offer(
      this.task.options.map((option, slot) => this.option(option, slot)),
    );
  }

  subject() {
    const { shape, char } = this.task;
    if (shape)
      return [
        drawGlyph(
          this.page.entry(shape.from).strokes || [],
          [{ strokes: shape.strokes, tone: 1, mark: "" }],
          { rest: "faint" },
        ),
      ];
    return [picture(this.page.entry(char), char, [], "plain")];
  }

  option(option, slot) {
    const button = element("button", "cj-option", [
      element("span", "cj-option-place", String(slot + 1)),
      this.face(option),
    ]);
    button.type = "button";
    button.dataset.slot = slot;
    button.dataset.action = "cangjie-tasks#pick";
    return button;
  }

  face(option) {
    if (option.cut) {
      const groups = option.cut.map((strokes, index) => ({
        strokes,
        tone: index + 1,
        mark: index + 1,
      }));
      const face = element("span", "cj-option-glyph", [
        drawGlyph(this.page.entry(this.task.char).strokes || [], groups, {
          rest: "faint",
        }),
        element(
          "span",
          "sr-only",
          option.cut.map((strokes) => strokes.join(" ")).join(" | "),
        ),
      ]);
      return face;
    }
    if (option.key)
      return han("span", "text-2xl", this.page.radical(option.key));
    return codeRow(this.page, option.code);
  }

  pick(slot) {
    const option = this.task.options[slot];
    if (!option || this.solved) return;

    this.solved = true;
    const right = slot === this.task.answer;
    const best = this.task.options[this.task.answer];
    this.desk.mark(slot, this.task.answer);
    const rows = right
      ? [[best, true]]
      : [
          [option, false],
          [best, true],
        ];
    this.desk.tell(
      right ? "right" : "wrong",
      rows.map(([row, good]) => this.reason(row, good)).filter(Boolean),
    );
    this.desk.settle(right);
  }

  reason(option, good) {
    const why = option.why || (good ? this.task.why : "");
    const lead = element(
      "span",
      good ? "font-semibold text-emerald-700" : "font-semibold text-red-700",
      good ? "✓ " : "✗ ",
    );
    const row = element("p", "", [lead]);
    if (option.key)
      row.append(
        han("span", "font-semibold", this.page.radical(option.key)),
        ` (${option.key.toUpperCase()}) `,
      );
    row.append(html("span", "", why));
    return row;
  }
}

export function buildTask(task, desk) {
  if (task.kind === "type") return new TypeTask(task, desk);
  if (task.kind === "line") return new LineTask(task, desk);
  return new ChooseTask({ ...task, ask: task.ask || "key" }, desk);
}
