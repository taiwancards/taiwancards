import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["name", "link"];

  connect() {
    this.base = this.linkTarget.href.split("#")[0];
    this.update();
  }

  update() {
    const name = this.nameTarget.value.trim();
    this.linkTarget.href = name
      ? `${this.base}#name=${encodeURIComponent(name)}`
      : this.base;
  }

  open(event) {
    if (event.isComposing) return;
    event.preventDefault();
    this.update();
    this.linkTarget.click();
  }
}
