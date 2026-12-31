import { Controller } from "@hotwired/stimulus";
import { drainOutbox } from "lib/exam_outbox";
import { best, history } from "lib/exam_paper";

const TONES = {
  saved:
    "rounded-xl border border-emerald-500/50 px-4 py-3 text-sm text-emerald-800 dark:text-emerald-300",
  trouble:
    "flex flex-wrap items-center gap-2 rounded-xl border border-amber-400 px-4 py-3 text-sm",
};

export default class extends Controller {
  static targets = ["best", "note"];
  static values = {
    template: String,
    account: String,
    exams: String,
    strings: Object,
  };

  connect() {
    const all = history();
    for (const node of this.bestTargets) {
      if (node.textContent.trim()) continue;
      const top = best(all[node.dataset.slug]);
      if (!top) continue;
      node.textContent = (node.dataset.template || this.templateValue)
        .replace("%{score}", top.raw)
        .replace("%{total}", top.total);
      node.hidden = false;
    }
    this.onlineHandler = () => this.drain();
    window.addEventListener("online", this.onlineHandler);
    void this.drain();
  }

  disconnect() {
    window.removeEventListener("online", this.onlineHandler);
  }

  async drain() {
    if (!this.accountValue) return;
    const summary = await drainOutbox({
      account: this.accountValue,
      exams: this.examsValue,
    });
    if (!summary || !this.hasNoteTarget) return;
    if (summary.rejected.length) this.note("rejected", "trouble");
    else if (summary.waiting.length) this.note("waiting", "trouble", true);
    else if (summary.saved.length) this.note("saved", "saved");
  }

  note(key, tone, retry = false) {
    const node = this.noteTarget;
    const text = document.createElement("span");
    text.className = "min-w-0 flex-1";
    text.textContent = this.stringsValue[key] || "";
    const children = [text];
    if (retry) {
      const button = document.createElement("button");
      button.type = "button";
      button.className =
        "min-h-11 rounded-lg border border-border px-3 text-sm font-medium hover:bg-muted mouse:min-h-9";
      button.dataset.examOutboxRetry = "";
      button.textContent = this.stringsValue.retry || "";
      button.addEventListener("click", () => this.drain());
      children.push(button);
    }
    node.className = TONES[tone];
    node.dataset.examNote = key;
    node.replaceChildren(...children);
    node.hidden = false;
  }
}
