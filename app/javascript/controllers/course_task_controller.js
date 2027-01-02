import { Controller } from "@hotwired/stimulus";
import { revealOptions } from "lib/aloud";
import { orderSolved, pairsVerdict } from "lib/course_answers";
import { keepPristine, storedVerdict } from "lib/lesson_store";

const RIGHT = ["border-emerald-500", "bg-emerald-500/10"];
const WRONG = ["border-red-500", "bg-red-500/10"];

export default class extends Controller {
  static targets = [
    "option",
    "feedback",
    "chunk",
    "tray",
    "left",
    "right",
    "note",
    "solution",
  ];
  static values = {
    kind: String,
    answer: Number,
    chunks: Array,
    accepts: Array,
    rightLabel: String,
    wrongLabel: String,
  };

  connect() {
    this.settled = false;
    this.placed = [];
    this.pendingLeft = null;
    this.pendingRight = null;
    this.matched = 0;
    const stored = storedVerdict(this.element);
    if (stored !== undefined) this.restore(stored);
  }

  restore(correct) {
    keepPristine(this.element);
    revealOptions(this.element);
    this.optionTargets.forEach((option) => {
      option.disabled = true;
      if (Number(option.dataset.slot) === this.answerValue) {
        option.classList.add(...RIGHT);
        this.mark(option, "✓");
      }
    });
    if (this.hasTrayTarget) {
      this.chunksValue.forEach((text) =>
        this.trayTarget.appendChild(this.token(text)),
      );
      if (correct) this.trayTarget.classList.add(...RIGHT, "border");
      this.chunkTargets.forEach((button) => {
        button.disabled = true;
        button.classList.add("opacity-40");
      });
    }
    [...this.leftTargets, ...this.rightTargets].forEach((button) => {
      button.disabled = true;
      button.classList.add(...RIGHT);
    });
    this.conclude(correct);
  }

  reveal() {
    revealOptions(this.element)?.focus({ preventScroll: true });
  }

  choose(event) {
    if (this.settled) return;
    revealOptions(this.element);
    const button = event.currentTarget;
    const slot = Number(button.dataset.slot);
    const correct = slot === this.answerValue;
    this.optionTargets.forEach((option) => {
      option.disabled = true;
      if (Number(option.dataset.slot) === this.answerValue) {
        option.classList.add(...RIGHT);
        this.mark(option, "✓");
      }
    });
    if (!correct) {
      button.classList.add(...WRONG);
      this.mark(button, "✗");
    }
    this.settle(correct);
  }

  place(event) {
    if (this.settled) return;
    const button = event.currentTarget;
    if (button.dataset.used === "true") return;
    button.dataset.used = "true";
    button.classList.add("opacity-40");
    const text = button.textContent.trim();
    this.placed.push(text);
    this.trayTarget.appendChild(this.token(text));
  }

  token(text) {
    const token = document.createElement("span");
    token.className = "rounded-md bg-muted px-2 py-1 text-base font-medium";
    token.lang = "zh-TW";
    token.textContent = text;
    return token;
  }

  reset() {
    if (this.settled) return;
    this.placed = [];
    this.trayTarget.replaceChildren();
    this.chunkTargets.forEach((button) => {
      button.dataset.used = "false";
      button.classList.remove("opacity-40");
    });
  }

  check() {
    if (this.settled) return;
    if (this.placed.length === 0) return;
    const correct = orderSolved(
      this.placed,
      this.chunksValue,
      this.acceptsValue,
    );
    this.chunkTargets.forEach((button) => (button.disabled = true));
    this.trayTarget.classList.add(...(correct ? RIGHT : WRONG), "border");
    if (!correct && this.hasSolutionTarget) this.solutionTarget.hidden = false;
    this.settle(correct);
  }

  pickLeft(event) {
    if (this.settled) return;
    const button = event.currentTarget;
    if (button.disabled) return;
    this.leftTargets.forEach((other) => other.classList.remove("bg-muted"));
    button.classList.add("bg-muted");
    this.pendingLeft = button;
    if (this.pendingRight) this.match(this.pendingRight);
  }

  pickRight(event) {
    if (this.settled) return;
    const button = event.currentTarget;
    if (button.disabled) return;
    if (this.pendingLeft) this.match(button);
    else this.hold(button);
  }

  hold(button) {
    this.rightTargets.forEach((other) => other.classList.remove("bg-muted"));
    button.classList.add("bg-muted");
    this.pendingRight = button;
  }

  match(button) {
    button.classList.remove("bg-muted");
    const same = button.dataset.slot === this.pendingLeft.dataset.slot;
    if (same) {
      [this.pendingLeft, button].forEach((element) => {
        element.disabled = true;
        element.classList.remove("bg-muted");
        element.classList.add(...RIGHT);
      });
      this.matched += 1;
      const verdict = pairsVerdict(this.matched, this.leftTargets.length);
      if (verdict !== null) this.settle(verdict);
    } else {
      button.classList.add(...WRONG);
      setTimeout(() => button.classList.remove(...WRONG), 600);
    }
    this.pendingLeft.classList.remove("bg-muted");
    this.pendingLeft = null;
    this.pendingRight = null;
  }

  mark(button, glyph) {
    const sign = document.createElement("span");
    sign.setAttribute("aria-hidden", "true");
    sign.className = "me-1.5 font-semibold";
    sign.textContent = glyph;
    button.prepend(sign);
  }

  settle(correct) {
    this.conclude(correct);
    this.dispatch("done", { detail: { correct } });
  }

  conclude(correct) {
    this.settled = true;
    if (this.hasFeedbackTarget) {
      this.feedbackTarget.textContent = correct
        ? `✓ ${this.rightLabelValue}`
        : `✗ ${this.wrongLabelValue}`;
      this.feedbackTarget.classList.add(
        correct ? "text-emerald-600" : "text-red-500",
      );
    }
    if (this.hasNoteTarget) this.noteTarget.hidden = false;
  }
}
