import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static values = { code: String };

  connect() {
    const bytes = Uint8Array.from(atob(this.codeValue), (char) =>
      char.charCodeAt(0),
    );
    const address = [...new TextDecoder().decode(bytes)].toReversed().join("");
    this.element.href = `mailto:${address}`;
  }
}
