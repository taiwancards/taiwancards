import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["frame"];

  connect() {
    this.blank = this.frameTarget.innerHTML;
    this.pressedOutside = false;
  }

  disconnect() {
    document.documentElement.classList.remove("overflow-hidden");
  }

  open() {
    if (this.element.open) return;
    this.element.showModal();
    document.documentElement.classList.add("overflow-hidden");
  }

  close() {
    if (this.element.open) this.element.close();
  }

  press(event) {
    this.pressedOutside = event.target === this.element;
  }

  backdrop(event) {
    if (this.pressedOutside && event.target === this.element) this.close();
    this.pressedOutside = false;
  }

  clear(event) {
    if (event.detail.success) event.target.reset();
  }

  reset() {
    document.documentElement.classList.remove("overflow-hidden");
    this.frameTarget.removeAttribute("src");
    this.frameTarget.innerHTML = this.blank;
  }
}
