import { Controller } from "@hotwired/stimulus";
import {
  lessonAnswers,
  rememberTask,
  storedTally,
  storeRoot,
} from "lib/lesson_store";

export default class extends Controller {
  static targets = ["tally", "score"];
  static values = { total: Number, counted: Array, tally: String };

  connect() {
    this.correct = 0;
    this.answered = 0;
    const root = storeRoot(this.element);
    if (root) {
      const ids = [...this.element.querySelectorAll("[data-task-id]")]
        .map((task) => task.dataset.taskId)
        .filter((id) => this.counts(id));
      ({ correct: this.correct, answered: this.answered } = storedTally(
        lessonAnswers(root),
        ids,
      ));
    }
    this.render();
    if (root) this.announce(true);
  }

  record(event) {
    const id = event.target.dataset.taskId;
    if (this.counts(id)) {
      this.answered += 1;
      if (event.detail.correct) this.correct += 1;
    }
    rememberTask(event.target, event.detail.correct);
    this.render();
    this.announce(false, { id, correct: event.detail.correct });
  }

  counts(id) {
    return !this.hasCountedValue || this.countedValue.includes(id);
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
      const said = this.tallyValue || "%{answered} / %{total}";
      this.tallyTarget.textContent = said
        .replace("%{answered}", this.answered)
        .replace("%{total}", this.totalValue)
        .replace("%{correct}", this.correct);
    }
    if (this.hasScoreTarget)
      this.scoreTarget.value = this.answered ? this.correct : "";
  }
}
