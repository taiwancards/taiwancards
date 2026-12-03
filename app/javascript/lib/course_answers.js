export function orderSolved(placed, chunks, accepts = []) {
  const exact =
    placed.length === chunks.length &&
    placed.every((text, index) => text === chunks[index]);
  return exact || (placed.length > 0 && accepts.includes(placed.join("")));
}

export function pairsVerdict(matched, total) {
  return matched === total ? true : null;
}
