import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";
import {
  forgetStore,
  keepPristine,
  lessonAnswers,
  pristineCopy,
  readStore,
  rememberReturn,
  rememberTab,
} from "lib/lesson_store";

export default class extends Controller {
  static targets = ["done", "mistakes", "copies"];
  static values = {
    placeUrl: String,
    label: String,
    doneText: String,
  };

  connect() {
    this.key = this.element.dataset.lessonStore;
    this.finished = false;
    this.session = {};
    this.tasks = new Map();
    this.element.querySelectorAll("[data-task-id]").forEach((task) => {
      keepPristine(task);
      if (!this.tasks.has(task.dataset.taskId)) {
        this.tasks.set(task.dataset.taskId, task);
      }
    });
    this.restoreTab();
    this.paintCounters();
    const quiz = this.controller("course-quiz");
    if (quiz) this.tally({ detail: quiz.snapshot(true) });
  }

  controller(identifier) {
    return this.application.getControllerForElementAndIdentifier(
      this.element,
      identifier,
    );
  }

  tabNames() {
    return [...this.element.querySelectorAll("[role='tab'][data-tab-name]")]
      .filter(
        (tab) => tab.closest("[data-controller~='tabs']") === this.element,
      )
      .map((tab) => tab.dataset.tabName);
  }

  restoreTab() {
    const names = this.tabNames();
    const tabs = this.controller("tabs");
    const linked = decodeURIComponent(window.location.hash.slice(1));
    const stored = readStore(this.key).tab || this.element.dataset.lessonTab;
    if (!linked && names.includes(stored)) {
      if (tabs) {
        if (stored !== tabs.activeValue) return tabs.show(stored);
      } else {
        const url = new URL(window.location.href);
        url.hash = stored;
        window.history.replaceState(window.history.state, "", url);
      }
      return this.save(stored);
    }
    this.save(tabs?.activeValue || this.tabOf(linked, names) || names[0]);
    this.openLinked(linked);
  }

  tabOf(linked, names) {
    if (names.includes(linked)) return linked;
    const target = linked && document.getElementById(linked);
    if (!target || !this.element.contains(target)) return null;
    return target.closest("[role='tabpanel'][data-tab-name]")?.dataset.tabName;
  }

  openLinked(linked) {
    const target = linked && document.getElementById(linked);
    if (!(target instanceof HTMLDetailsElement)) return;
    target.open = true;
    let frames = 30;
    const reveal = () => {
      if (target.offsetParent) {
        target.scrollIntoView({ block: "start" });
      } else if ((frames -= 1) > 0) {
        requestAnimationFrame(reveal);
      }
    };
    requestAnimationFrame(reveal);
  }

  moved(event) {
    this.save(event.detail.name);
  }

  save(tab) {
    this.tab = tab;
    rememberTab(this.key, tab);
    rememberReturn({
      href: `${window.location.pathname}${tab ? `#${tab}` : ""}`,
      label: this.labelValue,
    });
    this.sendPlace();
  }

  tally({ detail }) {
    const answer = detail.answer;
    if (answer?.id && !(answer.id in this.session)) {
      this.session[answer.id] = answer.correct;
    }
    if (!detail.restored) this.sendPlace();
    this.paintCounters();
    if (detail.total > 0 && detail.answered >= detail.total)
      this.finish(detail);
  }

  async sendPlace() {
    if (!this.placeUrlValue) return;
    try {
      const response = await this.post(this.placeUrlValue, {
        tab: this.tab,
        answers: lessonAnswers(this.element),
      });
      if (!response.ok) return;
      const result = await response.json();
      if (result.completed) this.completed(result);
    } catch {
      return;
    }
  }

  completed({ score, total }) {
    this.placeUrlValue = "";
    forgetStore(this.key);
    const mark = document.querySelector("[data-course-lesson-score]");
    if (!mark) return;
    mark.textContent = `✓ ${score}/${total}`;
    mark.hidden = false;
  }

  finish({ correct, total }) {
    if (this.finished) return;
    this.finished = true;
    if (this.hasDoneTarget) {
      this.doneTarget.textContent = this.doneTextValue
        .replace("%{score}", correct)
        .replace("%{total}", total);
      this.doneTarget.hidden = false;
    }
    this.showMistakes();
  }

  answers() {
    return { ...this.session, ...lessonAnswers(this.element) };
  }

  paintCounters() {
    const answers = this.answers();
    this.element.querySelectorAll("[data-drill-counter]").forEach((counter) => {
      const ids = [
        ...counter.closest("details").querySelectorAll("[data-task-id]"),
      ].map((task) => task.dataset.taskId);
      const done = ids.filter((id) => id in answers).length;
      counter.textContent = done >= ids.length ? "✓" : `${done}/${ids.length}`;
      counter.hidden = false;
    });
  }

  showMistakes() {
    if (!this.hasCopiesTarget) return;
    const answers = this.answers();
    const wrong = [...this.tasks.keys()].filter((id) => answers[id] === false);
    if (wrong.length === 0) return;
    const copies = wrong.map((id) => this.copy(id));
    copies
      .map((copy) => copy.querySelector("[data-task-number]"))
      .filter(Boolean)
      .forEach((number, index) => (number.textContent = `${index + 1}.`));
    this.copiesTarget.replaceChildren(...copies);
    this.mistakesTarget.hidden = false;
  }

  copy(id) {
    const node = pristineCopy(this.tasks.get(id));
    node.removeAttribute("data-task-id");
    node.removeAttribute("data-action");
    if (node.tagName === "LI") return node;
    const item = document.createElement("li");
    item.appendChild(node);
    return item;
  }

  post(url, body) {
    return fetch(url, {
      method: "POST",
      keepalive: true,
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        "X-CSRF-Token": csrfToken(),
      },
      body: JSON.stringify(body),
    });
  }
}
