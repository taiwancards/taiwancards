import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";

const settled = new Set();
const FLIGHT = {
  duration: 420,
  easing: "cubic-bezier(0.5, 0, 0.2, 1)",
  fill: "forwards",
};
const LANDING = { duration: 360, easing: "ease-out" };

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
    this.remember();
  }

  disconnect() {
    document.documentElement.classList.remove("overflow-hidden");
  }

  dismiss(event) {
    if (event?.type === "cancel") event.preventDefault();
    if (!this.element.open || this.leaving) return;

    this.leaving = true;
    this.remember();
    const button = this.newsButton();
    if (!button) return this.element.close();

    void this.flyTo(button).then(() => {
      this.element.close();
      button.animate(
        { transform: ["scale(1)", "scale(1.25)", "scale(1)"] },
        LANDING,
      );
    });
  }

  newsButton() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches)
      return null;

    const button = document.querySelector("[data-news-button]");
    return button?.checkVisibility?.() ? button : null;
  }

  flyTo(button) {
    const from = this.element.getBoundingClientRect();
    const to = button.getBoundingClientRect();
    const x = to.left + to.width / 2 - (from.left + from.width / 2);
    const y = to.top + to.height / 2 - (from.top + from.height / 2);
    const scale = Math.min(to.width / from.width, to.height / from.height);

    this.element.animate(
      { opacity: [1, 0] },
      { ...FLIGHT, pseudoElement: "::backdrop" },
    );
    const flight = this.element.animate(
      [
        { transform: "none", opacity: 1 },
        { opacity: 1, offset: 0.7 },
        { transform: `translate(${x}px, ${y}px) scale(${scale})`, opacity: 0 },
      ],
      FLIGHT,
    );
    return flight.finished.catch(() => {});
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
    this.remember();
    this.element.remove();
  }

  remember() {
    if (!this.urlValue || settled.has(this.versionValue)) return;

    settled.add(this.versionValue);
    this.report();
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
