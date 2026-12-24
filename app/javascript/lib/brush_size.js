const LENGTH = /^\d{1,2}([.,]\d{0,2})?$/;

export function largestCell(text, factor, cells) {
  const typed = text.normalize("NFKC").trim();
  if (!LENGTH.test(typed)) return null;

  const largest = Math.round(Number(typed.replace(",", ".")) * factor * 1000);
  const fitting = cells.filter((cell) => cell * 100 <= largest);
  return fitting.length ? Math.max(...fitting) : null;
}
