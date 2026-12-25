import { positionKey } from "lib/hotkeys";

const MARKS = {
  ",": "，",
  ".": "。",
  "?": "？",
  "!": "！",
  "\\": "、",
  "[": "「",
  "]": "」",
};
const PLACES = {
  Comma: "，",
  Period: "。",
  Backslash: "、",
  BracketLeft: "「",
  BracketRight: "」",
};
const SHIFTED = { Slash: "？", Digit1: "！" };

export const PUNCTUATION = Object.values(MARKS);

export function isMark(char) {
  return PUNCTUATION.includes(char);
}

export function markFor(event) {
  if (isMark(event.key)) return event.key;
  if (MARKS[event.key]) return MARKS[event.key];
  if (event.shiftKey) return SHIFTED[event.code] || null;
  return PLACES[event.code] || null;
}

export function letterFor(event) {
  const key = positionKey(event);
  return /^[a-z]$/i.test(key) ? key.toLowerCase() : null;
}

export function digitFor(event) {
  const key = positionKey(event);
  return /^[1-9]$/.test(key) ? Number(key) : null;
}
