import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";

const KEY = "han-font";
const FONTS = { sans: "taipei_sans" };

export default class extends Controller {
  static values = { url: String };

  connect() {
    if (!this.urlValue) return;

    const font = this.take();
    if (!font) return;

    const body = new FormData();
    body.append("inline", "1");
    body.append("user[han_font]", font);
    fetch(this.urlValue, {
      method: "PATCH",
      headers: { "X-CSRF-Token": csrfToken() },
      body,
    }).catch(() => {});
  }

  take() {
    try {
      const font = FONTS[localStorage.getItem(KEY)];
      localStorage.removeItem(KEY);
      return font;
    } catch {
      return undefined;
    }
  }
}
