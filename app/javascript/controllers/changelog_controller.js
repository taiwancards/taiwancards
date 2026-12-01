import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";

const settled = new Set();

export default class extends Controller {
  static values = { version: String, url: String };

  connect() {
    if (this.urlValue && settled.has(this.versionValue)) {
      this.element.remove();
      return;
    }
    this.pressedOutside = false;
    if (!this.element.open) this.element.showModal();
    document.documentElement.classList.add("overflow-hidden");
  }

  disconnect() {
    document.documentElement.classList.remove("overflow-hidden");
  }

  dismiss() {
    if (this.element.open) this.element.close();
  }

  press(event) {
    this.pressedOutside = event.target === this.element;
  }

  backdrop(event) {
    if (this.pressedOutside && event.target === this.element) this.dismiss();
    this.pressedOutside = false;
  }

  settle() {
    document.documentElement.classList.remove("overflow-hidden");
    if (this.urlValue && !settled.has(this.versionValue)) {
      settled.add(this.versionValue);
      this.report();
    }
    this.element.remove();
  }

  report() {
    if (!this.urlValue) return;

    const url = new URL(this.urlValue, window.location.origin);
    url.searchParams.set("version", this.versionValue);

    fetch(url, {
      method: "PATCH",
      credentials: "same-origin",
      keepalive: true,
      headers: {
        Accept: "application/json",
        "X-CSRF-Token": csrfToken(),
      },
    }).catch(() => {});
  }
}
