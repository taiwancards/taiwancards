import { Controller } from "@hotwired/stimulus";
import { clozeVerdict, gapFor } from "lib/cloze_answers";
import { keepPristine, storedVerdict } from "lib/lesson_store";

const RIGHT = ["bg-emerald-500/10", "text-emerald-700"];
const WRONG = ["border-red-500", "bg-red-500/10"];
const CHOSEN = [
  "border-solid",
  "border-primary",
  "ring-2",
  "ring-primary/40",
  "bg-primary/10",
];
const IDLE = ["border-dashed", "border-muted-foreground/50", "bg-muted"];
const USED = "opacity-40";
const FLASH_MS = 600;

export default class extends Controller {
  static targets = ["gap", "word", "reveal", "feedback"];
  static values = {
    answers: Array,
    rightLabel: String,
    wrongLabel: String,
    lateLabel: String,
  };

  connect() {
    this.filled = this.answersValue.map(() => null);
    this.sources = this.answersValue.map(() => null);
    this.locked = this.answersValue.map(() => false);
    this.chosen = null;
    this.firstVerdict = null;
    this.pending = 0;
    const stored = storedVerdict(this.element);
    if (stored !== undefined) this.restore(stored);
  }

  restore(correct) {
    keepPristine(this.element);
    this.firstVerdict = correct;
    this.answersValue.forEach((_, index) => this.lock(index));
    this.finish();
  }

  pick(event) {
    const word = event.currentTarget;
    if (this.pending > 0 || word.disabled) return;
    const index = gapFor(this.filled, this.chosen);
    if (index === null) return;
    this.fill(index, word);
    this.choose(null);
    if (clozeVerdict(this.filled, this.answersValue)) this.check();
  }

  tap(event) {
    if (this.pending > 0) return;
    const index = Number(event.currentTarget.dataset.index);
    if (this.locked[index]) return;
    if (this.filled[index] !== null) this.empty(index);
    this.choose(index);
  }

  fill(index, word) {
    this.filled[index] = word.textContent.trim();
    this.sources[index] = word;
    word.disabled = true;
    word.classList.add(USED);
    this.button(index).textContent = this.filled[index];
  }

  empty(index) {
    const word = this.sources[index];
    if (word) {
      word.disabled = false;
      word.classList.remove(USED);
    }
    this.filled[index] = null;
    this.sources[index] = null;
    const button = this.button(index);
    button.textContent = button.dataset.blank;
  }

  choose(index) {
    this.chosen = index;
    this.gapTargets.forEach((gap, position) => {
      const button = gap.querySelector("button");
      if (button) this.paint(button, CHOSEN, position === index);
    });
  }

  check() {
    const verdict = clozeVerdict(this.filled, this.answersValue);
    const correct = verdict.every(Boolean);
    if (this.firstVerdict === null) {
      this.firstVerdict = correct;
      this.dispatch("done", { detail: { correct } });
    }
    verdict.forEach((right, index) => {
      if (this.locked[index]) return;
      if (right) this.lock(index);
      else this.flash(index);
    });
    if (correct) this.finish();
    else this.say(this.wrongLabelValue, "text-red-500");
  }

  lock(index) {
    this.locked[index] = true;
    const gap = this.gapTargets[index];
    const template = gap.querySelector("template");
    gap.replaceChildren(template.content.cloneNode(true));
    gap.classList.add(...RIGHT);
  }

  flash(index) {
    const button = this.button(index);
    this.paint(button, WRONG, true);
    this.pending += 1;
    setTimeout(() => {
      this.paint(button, WRONG, false);
      this.empty(index);
      this.pending -= 1;
    }, FLASH_MS);
  }

  finish() {
    this.wordTargets.forEach((word) => (word.disabled = true));
    this.revealTargets.forEach((element) => (element.hidden = false));
    if (this.firstVerdict) {
      this.say(`✓ ${this.rightLabelValue}`, "text-emerald-600");
    } else {
      this.say(this.lateLabelValue, "text-muted-foreground");
    }
  }

  paint(button, classes, on) {
    button.classList.remove(...IDLE, ...CHOSEN, ...WRONG);
    button.classList.add(...(on ? classes : IDLE));
  }

  say(text, tone) {
    if (!this.hasFeedbackTarget) return;
    this.feedbackTarget.textContent = text;
    this.feedbackTarget.classList.remove(
      "text-emerald-600",
      "text-red-500",
      "text-muted-foreground",
    );
    this.feedbackTarget.classList.add(tone);
  }

  button(index) {
    return this.gapTargets[index].querySelector("button");
  }
}
