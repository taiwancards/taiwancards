export function gapFor(filled, chosen) {
  if (chosen !== null && chosen !== undefined && filled[chosen] === null) {
    return chosen;
  }
  const index = filled.indexOf(null);
  return index === -1 ? null : index;
}

export function clozeVerdict(filled, answers) {
  if (filled.length !== answers.length) return null;
  if (filled.some((word) => word === null)) return null;
  return filled.map((word, index) => word === answers[index]);
}
