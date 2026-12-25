import { Controller } from "@hotwired/stimulus";
import { cangjiePage } from "lib/cangjie_page";
import { load, pace, recordRun } from "lib/cangjie_progress";
import { element } from "lib/cangjie_tasks";

const ROUND = 20;

export default class extends Controller {
  static targets = ["bench", "mode", "stats", "start"];
  static values = { core: Array, exam: Array };

  connect() {
    this.page = cangjiePage();
    this.mode = "core";
    this.paintModes();
    this.paintStats();
  }

  pick(event) {
    this.mode = event.currentTarget.dataset.mode;
    this.paintModes();
  }

  paintModes() {
    this.modeTargets.forEach((button) =>
      button.setAttribute(
        "aria-pressed",
        String(button.dataset.mode === this.mode),
      ),
    );
  }

  start() {
    const pool = this.mode === "exam" ? this.examValue : this.coreValue;
    const seen = load().chars;
    const round = pool
      .map((char, order) => ({ char, order, right: seen[char]?.right || 0 }))
      .sort((a, b) => a.right - b.right || a.order - b.order)
      .slice(0, ROUND)
      .map(({ char }) => ({ kind: "type", char }));
    for (let i = round.length - 1; i > 0; i -= 1) {
      const j = Math.floor(Math.random() * (i + 1));
      [round[i], round[j]] = [round[j], round[i]];
    }

    this.benchTarget.hidden = false;
    this.startTarget.hidden = true;
    this.dispatch("open", {
      target: this.benchTarget,
      bubbles: false,
      detail: { tasks: round },
    });
  }

  finish({ detail: { right, total, ms } }) {
    recordRun("speed", right, total, ms);
    this.startTarget.textContent = this.page.label("another_round");
    this.startTarget.hidden = false;
    this.paintStats();
  }

  paintStats() {
    const rates = pace();
    if (!rates) return;

    const cells = [
      [
        this.page.label("pace"),
        `${Math.round(rates.current)} ${this.page.label("pace_unit")}`,
      ],
      [this.page.label("rounds"), rates.runs],
    ];
    if (rates.earlier > 0) {
      const delta = Math.round(
        ((rates.current - rates.earlier) / rates.earlier) * 100,
      );
      cells.push([
        this.page.label("delta"),
        `${delta > 0 ? "+" : ""}${delta}%`,
      ]);
    }

    this.statsTarget.replaceChildren(
      ...cells.map(([title, value]) =>
        element("div", "rounded-xl border border-border px-3 py-2", [
          element("div", "text-xs text-muted-foreground", title),
          element("div", "text-lg font-semibold tabular-nums", String(value)),
        ]),
      ),
    );
    this.statsTarget.hidden = false;
  }
}
