import { Controller } from "@hotwired/stimulus";
import { SpeechRecorder } from "lib/speech_recorder";
import { postGrade } from "lib/grade_request";
import { csrfToken } from "lib/csrf";

const QUIET_MS = 5000;
const MISSES_BEFORE_QUIZ = 2;

const LEVEL_CLASS = {
  green: "border-emerald-500 text-emerald-600",
  amber: "border-amber-500 text-amber-600",
  red: "border-red-500 text-red-600",
  dark: "border-red-600 text-red-700",
};

export default class extends Controller {
  static targets = [
    "record",
    "status",
    "syllable",
    "score",
    "attempts",
    "next",
    "form",
    "rating",
    "elapsed",
    "take",
    "fallback",
  ];
  static values = {
    gradeUrl: String,
    lexemeId: String,
    expected: Array,
    autoMs: Number,
    maxMs: Number,
    silenceMs: { type: Number, default: 900 },
    goodAt: Number,
    hardAt: Number,
    labelRecord: String,
    labelListening: String,
    labelScoring: String,
    labelQueued: String,
    labelBusy: String,
    labelMicDenied: String,
    labelOffline: String,
    labelSilence: String,
    labelAttempts: String,
    labelRetry: String,
  };

  connect() {
    this.startedAt = performance.now();
    this.recorder = new SpeechRecorder();
    this.passes = [];
    this.tries = 0;
    this.misses = 0;
    this.busy = false;
    if (this.autoMsValue > 0)
      this.autoTimer = setTimeout(() => this.toggle(), this.autoMsValue);
  }

  disconnect() {
    for (const key of ["autoTimer", "stopTimer"])
      if (this[key]) clearTimeout(this[key]);
    this.recorder?.release();
    this.player?.pause();
    this.dropTake();
  }

  keepTake(wav) {
    this.dropTake();
    this.takeUrl = URL.createObjectURL(wav);
    if (this.hasTakeTarget) this.takeTarget.hidden = false;
  }

  dropTake() {
    if (this.takeUrl) URL.revokeObjectURL(this.takeUrl);
    this.takeUrl = null;
  }

  playTake() {
    if (!this.takeUrl) return;
    this.player?.pause();
    this.player = new Audio(this.takeUrl);
    this.player.play().catch(() => {});
  }

  async toggle() {
    if (this.busy) return;
    if (this.recorder.recording) return this.finishRecording();

    this.clearAuto();
    this.busy = true;
    const started = await this.recorder.start();
    this.busy = false;
    if (!started) return this.toQuiz(this.labelMicDeniedValue);

    this.recordTarget.textContent = this.labelListeningValue;
    this.recordTarget.classList.add("bg-red-500", "text-white");
    this.setStatus(this.labelListeningValue);
    this.stopTimer = setTimeout(
      () => this.finishRecording(),
      this.maxMsValue || 6000,
    );
    this.recorder.watch({
      silenceMs: this.silenceMsValue,
      quietMs: Math.min(QUIET_MS, this.maxMsValue || QUIET_MS),
      onEnd: (spoke) => this.finishRecording(spoke),
    });
  }

  async finishRecording(spoke = true) {
    if (!this.recorder.recording) return;
    if (this.stopTimer) clearTimeout(this.stopTimer);
    this.recordTarget.textContent = this.labelRecordValue;
    this.recordTarget.classList.remove("bg-red-500", "text-white");

    const wav = await this.recorder.stop();
    if (!spoke) return this.miss(this.labelSilenceValue);
    if (!wav) return this.miss(this.labelRetryValue);

    this.keepTake(wav);
    this.setStatus(this.labelScoringValue);
    await this.grade(wav);
  }

  async grade(wav) {
    const form = new FormData();
    form.append("audio", wav, "utterance.wav");
    form.append("tonal", "true");
    form.append("locale", document.documentElement.lang);
    form.append("expected", JSON.stringify(this.expectedValue));
    form.append("text", this.expectedValue.map((part) => part.char).join(""));
    form.append("lexeme_id", this.lexemeIdValue);
    form.append("schedule", "false");

    try {
      const headers = {};
      const token = csrfToken();
      if (token) headers["X-CSRF-Token"] = token;
      const response = await postGrade(this.gradeUrlValue, form, headers, () =>
        this.setStatus(this.labelQueuedValue),
      );
      if (response.status === 503) return this.toQuiz(this.labelOfflineValue);
      if (response.status === 429) return this.miss(this.labelBusyValue);
      if (!response.ok) return this.miss(this.labelRetryValue);

      this.render(await response.json());
    } catch {
      this.miss(this.labelRetryValue);
    }
  }

  render(result) {
    this.setStatus("");
    const syllables = Array.isArray(result.syllables) ? result.syllables : [];

    syllables.forEach((syllable, index) => {
      const element = this.syllableTargets[index];
      if (!element || !syllable) return;

      element.className = `${element.dataset.base} ${LEVEL_CLASS[syllable.level] || "border-border"}`;
      const heard = element.querySelector("[data-heard]");
      if (heard) {
        const slips = (syllable.slips || []).slice(0, 2);
        heard.textContent = slips.map((slip) => slip.zhuyin).join(" ");
        heard.title = syllable.sounded_like || "";
      }
    });

    const overall = Math.round(
      Number(result.overall ?? this.average(syllables)) || 0,
    );
    this.tries += 1;
    this.paintScore(overall);
    if (overall < this.hardAtValue) return this.miss(this.labelRetryValue);

    this.passes.push(overall);
    if (this.hasNextTarget) this.nextTarget.hidden = false;
  }

  miss(text) {
    this.misses += 1;
    this.setStatus(text);
    if (this.misses >= MISSES_BEFORE_QUIZ && this.passes.length === 0)
      this.toQuiz(text);
  }

  pickTone() {
    this.toQuiz("");
  }

  toQuiz(text) {
    if (!this.hasFallbackTarget) return this.setStatus(text);

    this.element.replaceWith(this.fallbackTarget.content.cloneNode(true));
  }

  average(syllables) {
    const values = syllables
      .filter(Boolean)
      .map((syllable) => Number(syllable.overall) || 0);
    return values.length
      ? values.reduce((a, b) => a + b, 0) / values.length
      : 0;
  }

  paintScore(score) {
    if (this.hasScoreTarget) this.scoreTarget.textContent = score;
    if (this.hasAttemptsTarget) {
      this.attemptsTarget.textContent = this.labelAttemptsValue.replace(
        "%{count}",
        this.tries,
      );
    }
  }

  advance() {
    if (this.passes.length === 0) return;

    this.submit(this.verdict());
  }

  verdict() {
    const mean = this.passes.reduce((a, b) => a + b, 0) / this.passes.length;
    return mean >= this.goodAtValue ? "good" : "hard";
  }

  submit(rating) {
    this.ratingTarget.value = rating;
    if (this.hasElapsedTarget)
      this.elapsedTarget.value = Math.round(performance.now() - this.startedAt);
    this.formTarget.requestSubmit();
  }

  clearAuto() {
    if (this.autoTimer) clearTimeout(this.autoTimer);
    this.autoTimer = null;
  }

  setStatus(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text;
  }
}
