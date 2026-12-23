import { Controller } from "@hotwired/stimulus";
import { playClip } from "lib/clip";
import { csrfToken } from "lib/csrf";
import { typingElsewhere } from "lib/hotkeys";

const PAUSE_MS = 1000;

export default class extends Controller {
  static targets = [
    "round",
    "progress",
    "word",
    "meaning",
    "option",
    "why",
    "next",
    "done",
    "score",
  ];
  static values = { items: Array, set: String, url: String };

  connect() {
    this.position = -1;
    this.correct = 0;
    this.results = {};
    this.next();
  }

  disconnect() {
    clearTimeout(this.timer);
    this.clip?.stop();
    this.send();
  }

  next() {
    clearTimeout(this.timer);
    this.position += 1;
    this.item = this.itemsValue[this.position];
    if (!this.item) return this.finish();

    this.answered = false;
    this.nextTarget.hidden = true;
    this.wordTarget.textContent = "";
    this.meaningTarget.textContent = "";
    this.whyTarget.textContent = "";
    this.progressTarget.textContent = `${this.position + 1} / ${this.itemsValue.length}`;
    this.optionTargets.forEach((node, index) =>
      this.fill(node, this.item.options[index]),
    );
    this.play();
  }

  fill(node, option) {
    delete node.dataset.state;
    node.hidden = !option;
    if (!option) return;

    node.querySelector("[data-part=main]").textContent = option.main;
    node.querySelector("[data-part=sub]").textContent = option.sub;
  }

  play() {
    this.clip?.stop();
    if (this.item) this.clip = playClip(this.item.clip, this.item.stop_ms);
  }

  key(event) {
    if (typingElsewhere(event)) return;
    const node = this.optionTargets[Number(event.key) - 1];
    if (node && !node.hidden) this.grade(node);
  }

  choose(event) {
    this.grade(event.currentTarget);
  }

  grade(node) {
    if (this.answered || !this.item) return;
    this.answered = true;

    const index = Number(node.dataset.index);
    const good = index === this.item.answer;
    this.optionTargets[this.item.answer].dataset.state = "right";
    this.wordTarget.textContent = `${this.item.text} ${this.item.zhuyin}`;
    this.meaningTarget.textContent = this.item.meaning || "";
    this.tally(good);

    if (good) {
      this.timer = setTimeout(() => this.next(), PAUSE_MS);
      return;
    }

    node.dataset.state = "wrong";
    this.whyTarget.textContent = this.item.options[index].why;
    this.nextTarget.hidden = false;
    this.nextTarget.focus();
  }

  tally(good) {
    const [right, total] = this.results[this.item.contrast] || [0, 0];
    this.results[this.item.contrast] = [right + (good ? 1 : 0), total + 1];
    if (good) this.correct += 1;
  }

  finish() {
    this.roundTarget.hidden = true;
    this.doneTarget.hidden = false;
    this.scoreTarget.textContent = this.scoreTarget.dataset.template
      .replace("%{correct}", this.correct)
      .replace("%{total}", this.itemsValue.length);
    this.send();
  }

  send() {
    if (Object.keys(this.results).length === 0) return;

    const body = JSON.stringify({ set: this.setValue, results: this.results });
    this.results = {};
    fetch(this.urlValue, {
      method: "POST",
      keepalive: true,
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": csrfToken(),
      },
      body,
    }).catch(() => {});
  }
}
