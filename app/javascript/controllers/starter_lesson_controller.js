import { Controller } from "@hotwired/stimulus";
import {
  forgetStore,
  readStore,
  starterPlace,
  writeStore,
} from "lib/lesson_store";
import { scrollBehavior } from "lib/motion";

const ADVANCE_MS = 650;
const RIGHT = ["border-emerald-500", "bg-emerald-50", "text-emerald-700"];
const WRONG = ["border-red-500", "text-red-600"];

export default class extends Controller {
  static targets = ["intro", "step", "bar", "form", "symbols", "words"];
  static values = {
    right: String,
    wrong: String,
    slug: String,
    finished: Boolean,
  };

  connect() {
    this.results = { symbols: {}, words: {} };
    this.index = -1;
    if (this.finishedValue)
      return forgetStore(`starter-lesson:${this.slugValue}`);
    this.resume();
  }

  resume() {
    const place = starterPlace(
      readStore(`starter-lesson:${this.slugValue}`),
      this.stepTargets.length,
    );
    if (!place) return;
    this.results = place.results;
    this.store();
    this.introTarget.hidden = true;
    this.show(place.index);
  }

  disconnect() {
    if (this.timer) clearTimeout(this.timer);
  }

  start() {
    this.introTarget.hidden = true;
    this.next();
  }

  next() {
    if (this.timer) clearTimeout(this.timer);
    const reached = this.index + 1;
    if (reached >= this.stepTargets.length) {
      this.fill(reached);
      return this.finish();
    }

    this.show(reached);
    this.keep();
    window.scrollTo({ top: 0, behavior: scrollBehavior() });
    this.listen();
  }

  show(index) {
    this.fill(index);
    this.current?.setAttribute("hidden", "");
    this.index = index;
    this.current.hidden = false;
  }

  fill(reached) {
    const share = reached / this.stepTargets.length;
    this.barTarget.style.width = `${Math.round(share * 100)}%`;
  }

  keep() {
    writeStore(`starter-lesson:${this.slugValue}`, {
      index: this.index,
      steps: this.stepTargets.length,
      results: this.results,
    });
  }

  finish() {
    if (this.finished) return;
    this.finished = true;
    this.formTarget.requestSubmit();
  }

  answer(event) {
    const button = event.currentTarget;
    const step = this.current;
    if (step.dataset.solved) return;

    const { group, subject } = button.dataset;
    const correct = button.dataset.correct === "true";
    if (!(subject in this.results[group]))
      this.results[group][subject] = correct;
    this.store();
    this.keep();

    const feedback = step.querySelector("[data-feedback]");
    if (correct) {
      step.dataset.solved = "true";
      button.classList.add(...RIGHT);
      if (feedback) feedback.textContent = this.rightValue;
      this.timer = setTimeout(() => this.next(), ADVANCE_MS);
    } else {
      button.classList.add(...WRONG);
      button.disabled = true;
      if (feedback) feedback.textContent = this.wrongValue;
      this.listen();
    }
  }

  listen() {
    this.current.querySelector("[data-controller~='audio']")?.click();
  }

  store() {
    this.symbolsTarget.value = JSON.stringify(this.results.symbols);
    this.wordsTarget.value = JSON.stringify(this.results.words);
  }

  get current() {
    return this.stepTargets[this.index];
  }
}
