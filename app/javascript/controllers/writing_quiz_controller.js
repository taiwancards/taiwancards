import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";
import { activatesFocus, positionKey, typingElsewhere } from "lib/hotkeys";
import { WritingStage } from "lib/writing_stage";

const STAGES = ["watch", "trace", "recall"];
const ACTIVE_STEP = ["border-primary", "bg-primary/10", "text-primary"];
const PASSED_STEP = ["border-emerald-500", "text-emerald-700"];
const NEXT_MS = 700;

function pause(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export default class extends Controller {
  static targets = [
    "box",
    "square",
    "chip",
    "result",
    "reveal",
    "step",
    "note",
    "trace",
  ];
  static values = {
    gradeUrl: String,
    advanceUrl: String,
    lexemeId: String,
    stage: { type: String, default: "recall" },
    labelGood: String,
    labelHard: String,
    labelAgain: String,
    noteWatch: String,
    noteTrace: String,
    noteRecall: String,
  };

  connect() {
    this.active = true;
    this.startedAt = performance.now();
    this.finished = false;
    this.run = 0;
    this.board = new WritingStage({
      box: this.boxTarget,
      squares: this.squareTargets,
      chips: this.chipTargets,
    });
    this.enter(this.stageValue);
  }

  disconnect() {
    this.active = false;
    clearTimeout(this.advanceTimer);
    clearTimeout(this.stageTimer);
    this.board.release();
  }

  goto(event) {
    if (this.finished) return;
    this.enter(event.currentTarget.dataset.stage);
  }

  key(event) {
    if (event.repeat || typingElsewhere(event)) return;

    const key = positionKey(event);
    if (key === "r") this.replay();
    else if (key === "ArrowRight") void this.advance();
    else if (key === " " && !activatesFocus(event)) {
      event.preventDefault();
      this.reveal();
    }
  }

  replay() {
    if (this.finished) return;
    this.enter(this.stage);
  }

  startTrace() {
    this.enter("trace");
  }

  enter(stage) {
    if (!STAGES.includes(stage)) return;
    clearTimeout(this.stageTimer);
    if (stage !== this.stage) this.mistakes = 0;
    this.stage = stage;
    this.run += 1;
    const recalling = stage === "recall";
    this.board.clear({ named: !recalling, outlined: !recalling });
    this.renderSteps();
    if (this.hasTraceTarget) this.traceTarget.hidden = stage !== "watch";
    this.revealTarget.hidden = !recalling;
    this.setNote(this[`note${stage[0].toUpperCase()}${stage.slice(1)}Value`]);
    this.showResult("", true);
    if (stage === "watch") void this.animate(0);
    else this.quiz(0);
  }

  async animate(from) {
    const run = this.run;
    for (let index = from; index < this.board.size; index += 1) {
      const writer = this.board.show(index);
      this.board.name(index, true);
      await writer.animateCharacter();
      if (index < this.board.size - 1) await pause(NEXT_MS);
      if (!this.active || run !== this.run) return;
    }
  }

  quiz(index) {
    const tracing = this.stage === "trace";
    this.board.show(index).quiz({
      leniency: tracing ? 1.2 : 1.0,
      showHintAfterMisses: tracing ? 1 : 3,
      onMistake: () => {
        this.mistakes += 1;
      },
      onComplete: () => this.completeChar(index),
    });
  }

  completeChar(index) {
    this.board.markWritten(index);
    if (index < this.board.size - 1) {
      this.stageTimer = setTimeout(() => this.quiz(index + 1), NEXT_MS);
    } else if (this.stage === "trace") {
      this.stageTimer = setTimeout(() => this.enter("recall"), NEXT_MS);
    } else if (!this.finished) {
      this.finish();
    }
  }

  finish() {
    this.finished = true;
    const clean = this.mistakes === 0;
    this.revealTarget.disabled = true;
    void this.grade(clean ? "good" : "hard");
    this.showResult(clean ? this.labelGoodValue : this.labelHardValue, clean);
    this.advanceTimer = setTimeout(() => this.advance(), 1200);
  }

  reveal() {
    if (this.finished || this.stage !== "recall") return;
    this.finished = true;
    clearTimeout(this.stageTimer);
    this.revealTarget.disabled = true;
    this.board.writers.forEach((writer) => {
      writer.cancelQuiz();
      writer.showOutline();
    });
    void this.animate(this.board.index);
    void this.grade("again");
    this.showResult(this.labelAgainValue, false);
  }

  grade(rating) {
    const body = new URLSearchParams({
      lexeme_id: this.lexemeIdValue,
      rating,
      elapsed_ms: Math.round(performance.now() - this.startedAt),
    });
    this.grading = this.postGrade(body)
      .then((status) => (status === "retry" ? this.postGrade(body) : status))
      .then((status) => {
        if (status !== "ok") this.dispatch("failed", { detail: { rating } });
      });
    return this.grading;
  }

  async postGrade(body) {
    try {
      const response = await fetch(this.gradeUrlValue, {
        method: "POST",
        keepalive: true,
        headers: {
          "Content-Type": "application/x-www-form-urlencoded",
          "X-CSRF-Token": csrfToken(),
        },
        body,
      });
      if (response.ok) return "ok";
      return response.status >= 500 ? "retry" : "rejected";
    } catch {
      return "retry";
    }
  }

  async advance() {
    await this.grading;
    if (!this.active) return;
    if (this.advanceUrlValue) window.location.href = this.advanceUrlValue;
  }

  renderSteps() {
    const current = STAGES.indexOf(this.stage);
    this.stepTargets.forEach((step) => {
      const index = STAGES.indexOf(step.dataset.stage);
      step.classList.remove(...ACTIVE_STEP, ...PASSED_STEP);
      if (index === current) step.classList.add(...ACTIVE_STEP);
      else if (index < current) step.classList.add(...PASSED_STEP);
      step.setAttribute("aria-current", index === current ? "step" : "false");
    });
  }

  showResult(text, ok) {
    this.resultTarget.textContent = text;
    this.resultTarget.classList.toggle("text-emerald-600", ok);
    this.resultTarget.classList.toggle("text-amber-600", !ok);
  }

  setNote(text) {
    this.noteTarget.textContent = text || "";
  }
}
