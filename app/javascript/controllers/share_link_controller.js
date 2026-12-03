import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";
import { copyLink } from "lib/clipboard_link";

export default class extends Controller {
  async share(event) {
    event.preventDefault();
    if (this.busy) return;

    this.busy = true;
    const answer = this.request();
    const link = answer.then((data) => {
      if (!data.url) throw new Error("no link");
      return data.url;
    });

    try {
      await copyLink(link, navigator.clipboard, window.ClipboardItem);
      this.announce((await answer).toast);
    } catch {
      const data = await answer.catch(() => null);
      if (data?.url) window.location.assign(data.page);
      else if (data?.toast) this.announce(data.toast);
      else this.element.submit();
    } finally {
      this.busy = false;
    }
  }

  request() {
    return fetch(this.element.action, {
      method: "POST",
      headers: { Accept: "application/json", "X-CSRF-Token": csrfToken() },
      body: new FormData(this.element),
      credentials: "same-origin",
    }).then((response) => response.json());
  }

  announce(html) {
    if (html) document.body.insertAdjacentHTML("beforeend", html);
  }
}
