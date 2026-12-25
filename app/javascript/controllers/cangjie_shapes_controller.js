import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["bench", "row"];

  open(event) {
    const { char } = event.params;
    const row = this.rowTargets.find((node) =>
      node.contains(event.currentTarget),
    );
    row.after(this.benchTarget);
    this.benchTarget.hidden = false;
    this.dispatch("open", {
      target: this.benchTarget,
      bubbles: false,
      detail: { tasks: [{ kind: "type", char }] },
    });
  }
}
