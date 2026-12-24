import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["button", "status"];
  static values = {
    font: String,
    text: String,
    loading: String,
    failed: String,
  };

  connect() {
    if (this.fontValue) this.waitForFont();
  }

  print() {
    window.print();
  }

  async waitForFont() {
    this.buttonTarget.disabled = true;
    this.statusTarget.textContent = this.loadingValue;
    const loaded = await this.fontLoaded();
    if (!this.element.isConnected) return;

    this.buttonTarget.disabled = !loaded;
    this.statusTarget.textContent = loaded ? "" : this.failedValue;
  }

  async fontLoaded() {
    try {
      const faces = await document.fonts.load(
        `16px "${this.fontValue}"`,
        this.textValue,
      );
      return faces.length > 0;
    } catch {
      return false;
    }
  }
}
