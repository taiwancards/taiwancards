import { Controller } from "@hotwired/stimulus";

const GAP = 12;

export default class extends Controller {
  static targets = ["word", "panel", "card", "role"];
  static values = { roles: Object };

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
    this.name(button.dataset.role);
    this.uncover(button);
    if (event.detail === 0) this.panelTarget.focus({ preventScroll: true });
  }

  name(role) {
    if (!this.hasRoleTarget) return;
    this.roleTarget.dataset.role = role;
    this.roleTarget.textContent = this.rolesValue[role] ?? "";
  }

  uncover(button) {
    if (getComputedStyle(this.panelTarget).position !== "fixed") return;
    const phrase = button.closest(".wy-bridge") ?? button;
    const top = this.panelTarget.getBoundingClientRect().top;
    const hidden = phrase.getBoundingClientRect().bottom + GAP - top;
    const room = button.getBoundingClientRect().top - top * 0.25;
    const shift = Math.min(hidden, Math.max(room, 0));
    if (shift > 0) window.scrollBy({ top: shift, behavior: "instant" });
  }

  outside(event) {
    if (!this.panelTarget.classList.contains("is-open")) return;
    const target = event.target;
    if (!target.isConnected || this.panelTarget.contains(target)) return;
    if (this.wordTargets.some((word) => word.contains(target))) return;
    this.close();
  }

  close() {
    const opener = this.wordTargets.find((word) =>
      word.classList.contains("is-chosen"),
    );
    const inside = this.panelTarget.contains(document.activeElement);
    this.mark(null);
    this.panelTarget.classList.remove("is-open");
    this.panelTarget.innerHTML = this.blank;
    if (inside) opener?.focus({ preventScroll: true });
  }

  mark(chosen) {
    this.wordTargets.forEach((word) => {
      word.classList.toggle("is-chosen", word === chosen);
      word.setAttribute("aria-expanded", String(word === chosen));
    });
  }
}
