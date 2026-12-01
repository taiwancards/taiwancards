import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["items", "count", "missing", "publish"];
  static values = {
    lines: Object,
    empty: String,
    missing: String,
    complete: String,
  };

  connect() {
    this.rules = new Intl.PluralRules(document.documentElement.lang || "en");
    this.count();
  }

  count() {
    const empty = [];
    this.itemsTargets.forEach((field, index) => {
      const lines = field.value
        .split("\n")
        .filter((line) => line.trim() !== "").length;
      const badge = this.countTargets[index];
      if (badge) {
        badge.dataset.state = lines === 0 ? "empty" : "filled";
        badge.textContent = lines === 0 ? this.emptyValue : this.label(lines);
      }
      if (lines === 0) empty.push(field.dataset.language);
    });

    if (this.hasMissingTarget) {
      this.missingTarget.dataset.state = empty.length ? "missing" : "complete";
      this.missingTarget.textContent = empty.length
        ? this.missingValue.replace("%{languages}", empty.join(", "))
        : this.completeValue;
    }
    if (this.hasPublishTarget) this.publishTarget.disabled = empty.length > 0;
  }

  label(count) {
    const forms = this.linesValue;
    const form = forms[this.rules.select(count)] ?? forms.other ?? "%{count}";
    return form.replace("%{count}", count);
  }
}
