import { escapeHtml } from "lib/html";

const TONES = new Set(["ˊ", "ˇ", "ˋ", "˪", "˫"]);
const NEUTRAL = "˙";
const BASE_TONE = /\u2063([ˉˊˇˋ])/g;
const VOWEL_START = /^[aāáǎàoōóǒòeēéěè]/;
const DIGITS = [
  ["零", "ㄌㄧㄥˊ", "líng"],
  ["一", "ㄧ", "yī"],
  ["二", "ㄦˋ", "èr"],
  ["三", "ㄙㄢ", "sān"],
  ["四", "ㄙˋ", "sì"],
  ["五", "ㄨˇ", "wǔ"],
  ["六", "ㄌㄧㄡˋ", "liù"],
  ["七", "ㄑㄧ", "qī"],
  ["八", "ㄅㄚ", "bā"],
  ["九", "ㄐㄧㄡˇ", "jiǔ"],
];
const TEN = ["十", "ㄕˊ", "shí"];
const HUNDRED = ["百", "ㄅㄞˇ", "bǎi"];
const TWO = ["兩", "ㄌㄧㄤˇ", "liǎng"];

export const HAN_NAME = /^\p{Script=Han}+$/u;
export const ZHUYIN_SYLLABLE = /^˙?[ㄅ-ㄯㆠ-ㆿ]+[ˊˇˋ˪˫]?$/u;
export const PINYIN_SYLLABLE = /^\p{L}+$/u;

function tens(number) {
  const ten = Math.floor(number / 10);
  const unit = number % 10;
  const parts = ten === 1 ? [TEN] : [DIGITS[ten], TEN];
  return unit ? [...parts, DIGITS[unit]] : parts;
}

function hundreds(number) {
  const rest = number - 100;
  if (rest === 0) return [DIGITS[1], HUNDRED];
  if (rest < 10) return [DIGITS[1], HUNDRED, DIGITS[0], DIGITS[rest]];
  const ten = Math.floor(rest / 10);
  const unit = rest % 10;
  const parts = [DIGITS[1], HUNDRED, DIGITS[ten], TEN];
  return unit ? [...parts, DIGITS[unit]] : parts;
}

export function numberParts(number) {
  if (number === 2) return [TWO];
  if (number < 10) return [DIGITS[number]];
  if (number < 100) return tens(number);
  return hundreds(number);
}

export function pinyinWord(syllables) {
  return syllables
    .map((syllable, index) =>
      index > 0 && VOWEL_START.test(syllable) ? `'${syllable}` : syllable,
    )
    .join("");
}

export function ageReading(number) {
  const parts = numberParts(number);
  return {
    text: parts.map(([char]) => char).join(""),
    zhuyin: parts.map(([, zhuyin]) => zhuyin),
    pinyin: pinyinWord(parts.map(([, , pinyin]) => pinyin)),
  };
}

export function readingHtml(value) {
  const latin = /\p{Script=Latin}/u.test(value);
  const css = latin ? "tone-base tone-base-latin" : "tone-base";
  return escapeHtml(value).replace(
    BASE_TONE,
    (_, mark) => `<span class="${css}">${mark}</span>`,
  );
}

function rubyText(marked) {
  const base = [...marked.matchAll(BASE_TONE)].map((match) => match[1])[0];
  const syllable = marked.replace(BASE_TONE, "");
  const neutral = syllable.startsWith(NEUTRAL);
  let letters = neutral ? syllable.slice(NEUTRAL.length) : syllable;
  const last = letters.slice(-1);
  const tone = TONES.has(last) ? last : "";
  if (tone) letters = letters.slice(0, -1);
  const mark = neutral ? `<span class="t0">${NEUTRAL}</span>` : "";
  const toneMark = tone ? `<span class="t">${tone}</span>` : "";
  const baseMark = base ? `<span class="tone-base">${base}</span>` : "";
  const css = neutral ? ' class="neutral"' : "";
  return `<rt${css}>${mark}${escapeHtml(letters)}${toneMark}${baseMark}</rt>`;
}

export function rubyHtml(text, syllables, runClass) {
  const chars = [...text];
  if (chars.length === 0 || chars.length !== syllables.length) {
    return escapeHtml(text);
  }
  const pairs = chars
    .map(
      (char, index) =>
        `<ruby class="zy"><span class="base">${escapeHtml(char)}</span><rp>(</rp>${rubyText(syllables[index])}<rp>)</rp></ruby>`,
    )
    .join("");
  return `<span lang="zh-TW" class="zy-run ${escapeHtml(runClass)}">${pairs}</span>`;
}

export function parseReadings(table) {
  const readings = new Map();
  Object.entries(table || {}).forEach(([char, value]) => {
    const options = String(value)
      .split("|")
      .map((entry) => {
        const [zhuyin, pinyin] = entry.split(" ");
        return { zhuyin, pinyin };
      })
      .filter(
        ({ zhuyin, pinyin }) =>
          ZHUYIN_SYLLABLE.test(zhuyin || "") &&
          PINYIN_SYLLABLE.test(pinyin || ""),
      );
    if (options.length > 0) readings.set(char, options);
  });
  return readings;
}

export function suggestReading(name, readings) {
  if (!HAN_NAME.test(name)) return null;
  const chars = [...name];
  const picks = chars.map((char) => readings.get(char)?.[0]);
  return picks.every(Boolean) ? picks.map((pick) => ({ ...pick })) : null;
}
