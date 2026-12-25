const LONGEST = 5;

function subsequence(short, long) {
  let at = 0;
  for (const key of long) if (key === short[at]) at += 1;
  return at === short.length;
}

function sorted(code) {
  return [...code].sort().join("");
}

function lookalike(typed, right, confusables) {
  if (typed.length !== right.length) return null;
  const off = [...right].flatMap((key, at) => (typed[at] === key ? [] : [at]));
  if (off.length !== 1) return null;

  const pair = [typed[off[0]], right[off[0]]];
  return (
    confusables.find((row) => pair.every((key) => row.keys.includes(key))) ||
    null
  );
}

function tooLong(entry, typed, right) {
  if (right.length === 1) return "letter";
  if (entry.rule === "pair") return "pair";

  const parts = entry.parts || [];
  const head = parts.filter((part) => part.role === "head").length;
  if (!parts.length) return "long";
  if (!parts.some((part) => part.role)) return "other";
  if (!head) return "long_whole";

  const extra = [...right].findIndex((key, at) => key !== typed[at]);
  if (extra >= 0 && extra < head) return "long_head";
  return extra < 0 || extra > head ? "long_body" : "long";
}

export function litParts(entry, typed) {
  const right = entry.codes[0];
  let lit = 0;
  while (lit < typed.length && typed[lit] === right[lit]) lit += 1;
  return lit;
}

export function mistake(entry, typed, confusables = []) {
  const right = entry.codes[0];
  if (entry.not?.code === typed) return { kind: "trap", html: entry.not.text };

  const pair = lookalike(typed, right, confusables);
  if (pair) return { kind: "lookalike", html: pair.text };
  if (sorted(typed) === sorted(right)) return { kind: "order" };
  if (typed.length > right.length && subsequence(right, typed))
    return { kind: tooLong(entry, typed, right) };
  if (typed.length < right.length && subsequence(typed, right)) {
    const gap = [...right].findIndex((key, at) => key !== typed[at]);
    const name = entry.parts?.[gap]?.name;
    return name ? { kind: "short", name } : { kind: "short_plain" };
  }
  return { kind: "other" };
}

export class Attempt {
  constructor(char, entry, confusables = []) {
    this.char = char;
    this.entry = entry;
    this.confusables = confusables;
    this.typed = "";
    this.step = 0;
  }

  get clean() {
    return this.step === 0;
  }

  press(key) {
    if (this.typed.length < LONGEST) this.typed += key;
  }

  erase() {
    this.typed = this.typed.slice(0, -1);
  }

  reveal() {
    this.step = 3;
    this.typed = "";
  }

  candidates() {
    if (this.typed !== this.entry.codes[0]) return [this.char];
    const mates = this.entry.mates || [];
    return mates.includes(this.char) ? mates : [this.char];
  }

  commit(index = 0) {
    if (!this.typed) return null;

    if (!this.entry.codes.includes(this.typed)) {
      const found = mistake(this.entry, this.typed, this.confusables);
      const missed = this.typed;
      this.step = Math.min(
        3,
        Math.max(this.step + 1, found.kind === "other" ? 2 : 1),
      );
      this.typed = "";
      return { status: "wrong", typed: missed, mistake: found };
    }

    const picked = this.candidates()[index];
    if (!picked) return null;
    if (picked !== this.char)
      return {
        status: "other",
        char: picked,
        place: this.candidates().indexOf(this.char) + 1,
      };
    return { status: "right" };
  }
}
