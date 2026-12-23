import { Controller } from "@hotwired/stimulus";
import { clock, secondsLeft } from "lib/exam_paper";
import { SpeechRecorder } from "lib/speech_recorder";

const STARTED = "speaking-task:started";
const TICK_MS = 200;

const PHASES = {
  idle: { start: true },
  asking: { status: true },
  preparing: { status: true, clock: true },
  recording: { status: true, clock: true, stop: true },
  done: { start: true, take: true },
  failed: { start: true, status: true },
};

export default class extends Controller {
  static targets = ["start", "stop", "status", "clock", "take", "player"];
  static values = { prepare: Number, answer: Number, strings: Object };

  connect() {
    this.recorder = new SpeechRecorder();
    this.otherStarted = (event) => {
      if (event.detail !== this) this.cancel();
    };
    document.addEventListener(STARTED, this.otherStarted);
    this.enter("idle");
  }

  disconnect() {
    document.removeEventListener(STARTED, this.otherStarted);
    this.cancel();
    this.dropTake();
  }

  enter(phase, status = this.stringsValue[phase] || "") {
    const shown = PHASES[phase];
    this.phase = phase;
    this.element.dataset.speakingPhase = phase;
    this.startTarget.hidden = !shown.start;
    this.stopTarget.hidden = !shown.stop;
    this.statusTarget.hidden = !shown.status;
    this.clockTarget.hidden = !shown.clock;
    this.takeTarget.hidden = !shown.take;
    this.statusTarget.textContent = status;
    this.startTarget.textContent =
      this.stringsValue[phase === "done" ? "again" : "start"];
  }

  async start() {
    document.dispatchEvent(new CustomEvent(STARTED, { detail: this }));
    for (const sound of document.querySelectorAll("audio")) sound.pause();
    this.cancel();
    this.dropTake();
    const run = {};
    this.run = run;
    const recorder = new SpeechRecorder();
    this.recorder = recorder;
    this.enter("asking");
    const opened = await recorder.open();
    if (this.run !== run) return recorder.release();
    if (!opened) return this.fail(this.micProblem());

    if (this.prepareValue > 0) {
      this.enter("preparing");
      await this.countDown(this.prepareValue);
      if (this.run !== run) return;
    }
    const started = await recorder.start();
    if (this.run !== run) return;
    if (!started) return this.fail(this.micProblem());

    this.enter("recording");
    await this.countDown(this.answerValue);
    if (this.run !== run) return;
    const wav = await recorder.stop();
    if (this.run !== run) return;
    if (!wav) return this.fail(this.stringsValue.broken);
    this.run = null;

    this.takeUrl = URL.createObjectURL(wav);
    this.playerTarget.src = this.takeUrl;
    this.enter("done");
  }

  fail(reason) {
    this.run = null;
    this.enter("failed", reason);
  }

  finish() {
    if (this.phase === "recording") this.endCount?.();
  }

  cancel() {
    if (!this.run) return;
    this.run = null;
    this.endCount?.();
    if (this.recorder.recording) this.recorder.stop();
    else this.recorder.release();
    this.enter("idle");
  }

  countDown(seconds) {
    const until = Date.now() + seconds * 1000;
    return new Promise((resolve) => {
      const show = () => {
        this.clockTarget.textContent = clock(secondsLeft(until));
        if (Date.now() >= until) this.endCount?.();
      };
      const timer = setInterval(show, TICK_MS);
      this.endCount = () => {
        clearInterval(timer);
        this.endCount = null;
        resolve();
      };
      show();
    });
  }

  micProblem() {
    if (window.isSecureContext === false) return this.stringsValue.mic_insecure;
    const missing = ["NotFoundError", "OverconstrainedError"];
    return missing.includes(this.recorder.error?.name)
      ? this.stringsValue.mic_missing
      : this.stringsValue.mic_denied;
  }

  dropTake() {
    this.playerTarget.pause();
    this.playerTarget.removeAttribute("src");
    if (this.takeUrl) URL.revokeObjectURL(this.takeUrl);
    this.takeUrl = null;
  }
}
