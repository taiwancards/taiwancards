import { Controller } from "@hotwired/stimulus";
import {
  load,
  pace,
  passed,
  recordDone,
  recordVisit,
  typedChars,
} from "lib/cangjie_progress";

export default class extends Controller {
  static targets = [
    "panel",
    "lessons",
    "keys",
    "chars",
    "pace",
    "stage",
    "card",
    "cap",
    "chip",
    "resume",
    "resumeTitle",
    "done",
    "finish",
  ];
  static values = { slug: String };

  connect() {
    if (this.slugValue) recordVisit(this.slugValue);
    this.paint();
  }

  finish() {
    recordDone(this.slugValue);
    this.paint();
  }

  paint() {
    const state = load();
    this.decorate(state);
    this.fill(state);
    this.resume(state);
    if (this.hasFinishTarget) {
      const done = passed(this.slugValue, state);
      this.finishTarget.hidden = done;
      this.doneTarget.hidden = !done;
    }
  }

  decorate(state) {
    [...this.cardTargets, ...this.capTargets].forEach((node) =>
      node.toggleAttribute("data-passed", passed(node.dataset.slug, state)),
    );
    const typed = typedChars(state);
    this.chipTargets.forEach((chip) =>
      chip.toggleAttribute("data-passed", typed.has(chip.dataset.char)),
    );
    this.stageTargets.forEach((stage) => {
      const cards = this.cardTargets.filter(
        (card) => card.dataset.stage === stage.dataset.stage,
      );
      stage.textContent = `${this.passedCards(cards).length} / ${cards.length}`;
    });
  }

  passedCards(cards = this.cardTargets) {
    return cards.filter((card) => card.hasAttribute("data-passed"));
  }

  resume(state) {
    if (!this.hasResumeTarget) return;

    const from = Math.max(
      0,
      this.cardTargets.findIndex((card) => card.dataset.slug === state.last),
    );
    const order = [
      ...this.cardTargets.slice(from),
      ...this.cardTargets.slice(0, from),
    ];
    const next = order.find((card) => !card.hasAttribute("data-passed"));
    if (!next) return;
    this.resumeTarget.href = next.href;
    this.resumeTitleTarget.textContent = next.dataset.title;
    if (state.last || this.passedCards().length)
      this.resumeTarget.dataset.started = "true";
  }

  fill(state) {
    if (!this.hasPanelTarget) return;

    const done = this.passedCards();
    const keyed = this.cardTargets.filter((card) => card.dataset.key);
    const keys = done.filter((card) => card.dataset.key);
    this.lessonsTarget.textContent = `${done.length} / ${this.cardTargets.length}`;
    this.keysTarget.textContent = `${keys.length} / ${keyed.length}`;
    this.charsTarget.textContent = typedChars(state).size;

    const rates = pace(state);
    if (!rates) return;
    const delta =
      rates.earlier > 0
        ? ` (${rates.current >= rates.earlier ? "↑" : "↓"}${Math.abs(Math.round(((rates.current - rates.earlier) / rates.earlier) * 100))}%)`
        : "";
    this.paceTarget.textContent = `${Math.round(rates.current)}${delta}`;
  }
}
