import { Controller } from "@hotwired/stimulus";
import {
  lessonAnswers,
  rememberTask,
  storeRoot,
  storedTally,
} from "lib/lesson_store";

export default class extends Controller {
  static targets = ["tally", "score"];
  static values = { total: Number };

  connect() {
    this.correct = 0;
    this.answered = 0;
    const root = storeRoot(this.element);
    if (root) {
      const ids = [...this.element.querySelectorAll("[data-task-id]")].map(
        (task) => task.dataset.taskId,
      );
      ({ correct: this.correct, answered: this.answered } = storedTally(
        lessonAnswers(root),
        ids,
      ));
    }
    this.render();
    if (root) this.announce(true);
  }

  record(event) {
    this.answered += 1;
    if (event.detail.correct) this.correct += 1;
    rememberTask(event.target, event.detail.correct);
    this.render();
    this.announce(false, {
      id: event.target.dataset.taskId,
      correct: event.detail.correct,
    });
  }

  announce(restored, answer = null) {
    this.dispatch("tally", { detail: { ...this.snapshot(restored), answer } });
  }

  snapshot(restored) {
    return {
      correct: this.correct,
      answered: this.answered,
      total: this.totalValue,
      restored,
    };
  }

  render() {
    if (this.hasTallyTarget) {
      this.tallyTarget.textContent = `${this.correct} / ${this.totalValue}`;
    }
    if (this.hasScoreTarget)
      this.scoreTarget.value = this.answered ? this.correct : "";
  }
}
