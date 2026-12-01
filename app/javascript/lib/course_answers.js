export function orderSolved(placed, chunks) {
  return (
    placed.length === chunks.length &&
    placed.every((text, index) => text === chunks[index])
  );
}

export function pairsVerdict(matched, total) {
  return matched === total ? true : null;
}
