import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["word", "panel", "card"];

  connect() {
    this.blank = this.panelTarget.innerHTML;
  }

  disconnect() {
    this.close();
  }

  open(event) {
    const button = event.currentTarget;
    const card = this.cardTargets.find(
      (template) => template.dataset.word === button.dataset.word,
    );
    if (!card) return;
    this.mark(button);
    this.panelTarget.replaceChildren(card.content.cloneNode(true));
    this.panelTarget.classList.add("is-open");
  }

  outside(event) {
    if (!this.panelTarget.classList.contains("is-open")) return;
    const target = event.target;
    if (!target.isConnected || this.panelTarget.contains(target)) return;
    if (this.wordTargets.some((word) => word.contains(target))) return;
    this.close();
  }

  close() {
    this.mark(null);
    this.panelTarget.classList.remove("is-open");
    this.panelTarget.innerHTML = this.blank;
  }

  mark(chosen) {
    this.wordTargets.forEach((word) => {
      word.classList.toggle("is-chosen", word === chosen);
    });
  }
}
