import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";

export default class extends Controller {
  static values = { url: String, source: String, slug: String };

  async record(event) {
    try {
      await fetch(this.urlValue, {
        method: "POST",
        keepalive: true,
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-CSRF-Token": csrfToken(),
        },
        body: JSON.stringify({
          source: this.sourceValue,
          slug: this.slugValue,
          task: event.target.dataset.taskId,
          correct: event.detail.correct,
        }),
      });
    } catch {}
  }
}
