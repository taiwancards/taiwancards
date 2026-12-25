import { Controller } from "@hotwired/stimulus";
import { cangjiePage } from "lib/cangjie_page";
import { lessonScore, recordChar, recordLesson } from "lib/cangjie_progress";
import { buildTask, element, japanNote } from "lib/cangjie_tasks";

export default class extends Controller {
  static targets = [
    "stage",
    "question",
    "visual",
    "japan",
    "typed",
    "options",
    "feedback",
    "live",
    "help",
    "next",
    "again",
    "tally",
    "chip",
    "best",
    "slot",
  ];
  static values = { tasks: Array, mode: String, slug: String };

  connect() {
    this.page = cangjiePage();
    this.paintBest();
    this.restart();
  }

  get quiz() {
    return this.modeValue === "quiz";
  }

  get brisk() {
    return this.modeValue === "speed";
  }

  get swift() {
    return this.brisk || this.modeValue === "ladder";
  }

  get typing() {
    return this.open && this.current.typing;
  }

  get open() {
    return this.phase === "asking" || this.phase === "settled";
  }

  get wantsMark() {
    return this.phase === "asking" && this.current.wantsMark;
  }

  get typed() {
    return this.phase === "asking" ? this.current.typed : "";
  }

  get candidates() {
    return this.phase === "asking" ? this.current.candidates() : [];
  }

  restart() {
    this.queue = this.tasksValue;
    this.missed = [];
    this.returning = false;
    this.right = 0;
    this.spent = 0;
    this.index = 0;
    this.chipTargets.forEach((chip) => delete chip.dataset.done);
    this.stackJapan();
    this.render();
  }

  load(event) {
    this.tasksValue = event.detail.tasks;
    this.restart();
    this.activate();
  }

  again() {
    this.restart();
    this.activate();
  }

  jump(event) {
    this.index = Number(event.currentTarget.dataset.index);
    this.render();
    this.activate();
  }

  activate() {
    this.dispatch("activate", { detail: { surface: this } });
  }

  render() {
    if (!this.queue.length) return this.rest();
    if (this.index >= this.queue.length) return this.turn();

    this.phase = "asking";
    this.startedAt = this.markedAt = performance.now();
    this.optionsTarget.replaceChildren();
    this.optionsTarget.hidden = true;
    this.current = buildTask(this.queue[this.index], this);
    this.questionTarget.innerHTML = this.current.question;
    this.stageTarget.setAttribute(
      "role",
      this.current.typing ? "application" : "group",
    );
    this.stageTarget.setAttribute(
      "aria-label",
      `${this.questionTarget.textContent} ${this.current.name}`,
    );
    this.typedTarget.hidden = !this.current.typing;
    this.helpTarget.hidden = !this.current.typing || this.brisk;
    this.nextTarget.hidden = true;
    this.againTarget.hidden = true;
    if (!this.carried) this.tell("hint", []);
    this.carried = false;
    this.paintTally();
    this.current.render();
    this.compareJapan(this.queue[this.index]);
    this.dispatch("change");
  }

  rest() {
    this.phase = "resting";
    this.dispatch("change");
  }

  turn() {
    if (this.quiz && !this.returning) {
      this.total = this.queue.length;
      recordLesson(this.slugValue, this.right, this.total);
      this.paintBest();
      if (this.missed.length) {
        this.queue = this.missed;
        this.returning = true;
        this.index = 0;
        this.render();
        return this.tell("hint", [
          element("p", "font-medium", this.page.label("returning")),
        ]);
      }
    }
    this.finish();
  }

  finish() {
    const total = this.quiz ? this.total : this.queue.length;
    this.phase = "finished";
    this.questionTarget.textContent = this.page.label("done");
    this.show(element("p", "cj-score", `${this.right} / ${total}`));
    this.spell([]);
    this.compareJapan(null);
    this.optionsTarget.hidden = true;
    this.tell("hint", []);
    this.announce(`${this.page.label("done")} ${this.right} / ${total}`);
    this.close(total);
  }

  close(total) {
    this.helpTarget.hidden = true;
    this.nextTarget.hidden = true;
    this.againTarget.hidden = false;
    this.tallyTarget.textContent = "";
    this.dispatch("change");
    this.dispatch("finish", {
      detail: { right: this.right, total, ms: this.spent },
    });
  }

  settle(clean, { onward = false } = {}) {
    this.phase = "settled";
    this.spent += performance.now() - this.startedAt;
    if (clean && !this.returning) this.right += 1;
    if (!clean && !this.returning) this.missed.push(this.queue[this.index]);
    if (this.chipTargets[this.index])
      this.chipTargets[this.index].dataset.done = "true";
    this.helpTarget.hidden = true;
    this.paintTally();

    const last = this.index === this.queue.length - 1;
    if (this.modeValue === "practice" && last) {
      this.phase = "finished";
      return this.close(this.queue.length);
    }
    if (onward) {
      this.carried = true;
      this.phase = "asking";
      this.index += 1;
      return this.render();
    }
    this.nextTarget.hidden = false;
    this.dispatch("change");
  }

  next() {
    if (this.phase !== "settled") return;
    this.index += 1;
    this.render();
    this.activate();
    this.stageTarget.focus({ preventScroll: true });
  }

  reveal() {
    if (this.phase !== "asking") return;
    this.current.reveal();
    this.activate();
    this.stageTarget.focus({ preventScroll: true });
    this.dispatch("change");
  }

  pick(event) {
    this.choose(Number(event.currentTarget.dataset.slot));
  }

  choose(slot) {
    if (this.phase !== "asking" || this.current.typing) return;
    this.activate();
    this.current.pick(slot);
  }

  press(key) {
    if (this.phase !== "asking") return;
    this.current.press(key);
    this.announce(this.page.radical(key));
    this.dispatch("change");
  }

  erase() {
    if (this.phase !== "asking") return;
    this.current.erase();
    this.announce(
      [...this.current.typed].map((key) => this.page.radical(key)).join(" "),
    );
    this.dispatch("change");
  }

  commit(index = 0) {
    if (this.phase !== "asking") return;
    this.current.commit(index);
    this.dispatch("change");
  }

  punctuate(mark) {
    if (this.phase !== "asking") return;
    this.current.punctuate(mark);
    this.dispatch("change");
  }

  record(char, clean) {
    const now = performance.now();
    recordChar(char, clean, clean ? now - this.markedAt : null);
    this.markedAt = now;
  }

  show(...nodes) {
    this.visualTarget.replaceChildren(...nodes);
  }

  stackJapan() {
    if (!this.hasJapanTarget) return;

    const chars = this.tasksValue
      .filter((task) => task.kind !== "line" && task.char)
      .map((task) => task.char);
    this.japanTarget.replaceChildren(
      ...[...new Set(chars)]
        .map((char) => japanNote(this.page, char))
        .filter(Boolean),
    );
  }

  compareJapan(task) {
    if (!this.hasJapanTarget) return;

    const rows = [...this.japanTarget.children];
    rows.forEach((row) =>
      row.toggleAttribute("data-open", row.dataset.char === task?.char),
    );
    const open = rows.find((row) => row.hasAttribute("data-open"));
    this.stageTarget.ariaDescription = open?.textContent || null;
  }

  spell(chips) {
    this.typedTarget.replaceChildren(...chips);
  }

  offer(buttons) {
    this.optionsTarget.replaceChildren(...buttons);
    this.optionsTarget.hidden = false;
  }

  mark(chosen, answer) {
    [...this.optionsTarget.children].forEach((button, slot) => {
      button.disabled = true;
      if (slot === answer) button.dataset.verdict = "right";
      else if (slot === chosen) button.dataset.verdict = "wrong";
    });
  }

  tell(tone, nodes) {
    this.feedbackTarget.dataset.tone = nodes.length ? tone : "none";
    this.feedbackTarget.replaceChildren(...nodes);
    if (nodes.length) this.announce(this.feedbackTarget.textContent);
  }

  announce(text) {
    this.liveTarget.textContent = text;
  }

  shake() {
    this.visualTarget
      .querySelector(".cj-cell-now")
      ?.classList.add("cj-cell-wrong");
  }

  paintTally() {
    this.tallyTarget.textContent =
      this.queue.length > 1
        ? `${this.index + 1} / ${this.queue.length}${this.quiz && !this.returning ? ` · ✓ ${this.right}` : ""}`
        : "";
    this.chipTargets.forEach((chip, at) =>
      chip.setAttribute("aria-pressed", String(at === this.index)),
    );
  }

  paintBest() {
    if (!this.hasBestTarget) return;
    const row = lessonScore(this.slugValue);
    this.bestTarget.textContent = row
      ? this.page.label("best", { right: row.best, total: row.total })
      : "";
  }
}
