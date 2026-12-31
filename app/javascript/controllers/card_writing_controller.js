import { Controller } from "@hotwired/stimulus";
import { positionKey, typingElsewhere } from "lib/hotkeys";
import { WritingStage } from "lib/writing_stage";

const SETTLE_MS = 900;

export default class extends Controller {
  static targets = [
    "box",
    "square",
    "chip",
    "result",
    "rating",
    "elapsed",
    "form",
    "hint",
    "skip",
  ];
  static values = {
    labelCorrect: String,
    labelHinted: String,
    labelSkipped: String,
  };

  connect() {
    this.startedAt = performance.now();
    this.mistakes = 0;
    this.hinted = false;
    this.finished = false;
    this.board = new WritingStage({
      box: this.boxTarget,
      squares: this.squareTargets,
      chips: this.chipTargets,
    });
    this.quiz(0);
  }

  disconnect() {
    clearTimeout(this.timer);
    this.board.release();
  }

  quiz(index) {
    this.hintTarget.disabled = false;
    this.board.show(index).quiz({
      leniency: 1.0,
      showHintAfterMisses: false,
      onMistake: () => {
        this.mistakes += 1;
      },
      onComplete: () => this.complete(index),
    });
  }

  complete(index) {
    this.board.markWritten(index);
    if (index < this.board.size - 1) {
      this.timer = setTimeout(() => this.quiz(index + 1), SETTLE_MS);
      return;
    }
    const clean = !this.hinted && this.mistakes === 0;
    this.settle(
      clean ? "good" : "hard",
      clean ? this.labelCorrectValue : this.labelHintedValue,
    );
  }

  key(event) {
    if (event.repeat || typingElsewhere(event)) return;

    const key = positionKey(event);
    if (key === "h") this.hint();
    else if (key === "ArrowLeft") this.skip();
  }

  hint() {
    if (this.finished) return;

    this.hinted = true;
    this.board.writers[this.board.index].showOutline();
    this.hintTarget.disabled = true;
  }

  skip() {
    if (this.finished) return;

    clearTimeout(this.timer);
    this.board.writers.forEach((writer, index) => {
      writer.cancelQuiz();
      writer.showCharacter();
      this.board.name(index, true);
    });
    this.settle("again", this.labelSkippedValue);
  }

  settle(rating, label) {
    if (this.finished) return;

    this.finished = true;
    this.show(label, rating === "good");
    this.hintTarget.disabled = true;
    this.skipTarget.disabled = true;
    this.timer = setTimeout(() => this.submit(rating), SETTLE_MS);
  }

  submit(rating) {
    this.ratingTarget.value = rating;
    this.elapsedTarget.value = Math.round(performance.now() - this.startedAt);
    this.formTarget.requestSubmit();
  }

  show(text, ok) {
    this.resultTarget.textContent = text;
    this.resultTarget.classList.toggle("text-emerald-600", ok);
    this.resultTarget.classList.toggle("text-amber-600", !ok);
  }
}
