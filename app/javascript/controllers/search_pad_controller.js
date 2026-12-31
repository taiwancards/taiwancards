import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["field", "panel", "pane", "tab"];

  connect() {
    this.dismiss = this.dismiss.bind(this);
    document.addEventListener("pointerdown", this.dismiss);
  }

  disconnect() {
    document.removeEventListener("pointerdown", this.dismiss);
  }

  toggle(event) {
    event.preventDefault();
    const { mode } = event.params;
    if (this.open && this.mode === mode) return this.close();

    this.panelTarget.classList.remove("hidden");
    this.muteKeyboard();
    this.show(mode);
  }

  expand() {
    this.element.dataset.searching = "true";
  }

  leave(event) {
    if (this.element.contains(event.relatedTarget)) return;
    if (event.relatedTarget || !this.open) this.collapse();
  }

  holdFocus(event) {
    event.preventDefault();
  }

  collapse() {
    delete this.element.dataset.searching;
  }

  close() {
    this.panelTarget.classList.add("hidden");
    this.restoreKeyboard();
    this.fieldTarget.focus({ preventScroll: true });
  }

  dismiss(event) {
    if (event.composedPath().includes(this.element)) return;

    this.collapse();
    if (!this.open) return;
    this.panelTarget.classList.add("hidden");
    this.restoreKeyboard();
  }

  muteKeyboard() {
    if (window.matchMedia("(pointer: coarse)").matches)
      this.fieldTarget.inputMode = "none";
  }

  restoreKeyboard() {
    this.fieldTarget.inputMode = "";
  }

  get open() {
    return !this.panelTarget.classList.contains("hidden");
  }

  pick(event) {
    this.show(event.currentTarget.dataset.mode);
  }

  get mode() {
    return this.tabTargets.find((tab) => tab.ariaPressed === "true")?.dataset
      .mode;
  }

  show(mode) {
    this.tabTargets.forEach((tab) =>
      tab.setAttribute("aria-pressed", String(tab.dataset.mode === mode)),
    );
    this.paneTargets.forEach((pane) =>
      pane.classList.toggle("hidden", pane.dataset.mode !== mode),
    );
    this.fieldTarget.focus({ preventScroll: true });
  }

  insert(event) {
    event.preventDefault();
    this.write(event.currentTarget.dataset.symbol || "");
  }

  accept(event) {
    this.write(event.detail.character || "");
  }

  write(symbol) {
    if (!symbol) return;

    const field = this.fieldTarget;
    const start = field.selectionStart ?? field.value.length;
    const end = field.selectionEnd ?? start;

    field.value = field.value.slice(0, start) + symbol + field.value.slice(end);
    const caret = start + symbol.length;
    field.setSelectionRange(caret, caret);
    field.focus({ preventScroll: true });
    field.dispatchEvent(new Event("input", { bubbles: true }));
  }

  backspace(event) {
    event.preventDefault();

    const field = this.fieldTarget;
    const start = field.selectionStart ?? field.value.length;
    const end = field.selectionEnd ?? start;

    if (start === end && start === 0) return;

    const from = start === end ? start - 1 : start;
    field.value = field.value.slice(0, from) + field.value.slice(end);
    field.setSelectionRange(from, from);
    field.focus({ preventScroll: true });
    field.dispatchEvent(new Event("input", { bubbles: true }));
  }
}
