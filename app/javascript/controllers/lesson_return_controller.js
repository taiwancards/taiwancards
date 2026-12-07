import { Controller } from "@hotwired/stimulus";
import { forgetReturn, readReturn } from "lib/lesson_store";

export default class extends Controller {
  static targets = ["link", "label"];
  static values = { mode: String };

  connect() {
    if (this.modeValue === "forget") {
      forgetReturn();
      return;
    }
    if (this.modeValue === "here") return;
    const entry = readReturn();
    if (!entry) return;
    this.linkTarget.href = entry.href;
    this.labelTarget.textContent = entry.label;
    this.element.hidden = false;
  }
}
