const HEAD = 5;

function down({ x, y }, end) {
  const middle = (y + end.y) / 2;
  const stop = end.y - HEAD;
  return [
    `M${x} ${y}`,
    `C${x} ${middle} ${end.x} ${middle} ${end.x} ${stop}`,
    `M${end.x - HEAD} ${stop - 1}`,
    `L${end.x} ${end.y}`,
    `L${end.x + HEAD} ${stop - 1}`,
  ];
}

function across({ x, y }, end) {
  const middle = (x + end.x) / 2;
  const stop = end.x - HEAD;
  return [
    `M${x} ${y}`,
    `C${middle} ${y} ${middle} ${end.y} ${stop} ${end.y}`,
    `M${stop - 1} ${end.y - HEAD}`,
    `L${end.x} ${end.y}`,
    `L${stop - 1} ${end.y + HEAD}`,
  ];
}

export function arrowPath(old, now, frame, tall) {
  const parts = tall
    ? across(
        { x: old.right - frame.left + 2, y: centerY(old, frame) },
        { x: now.left - frame.left - 2, y: centerY(now, frame) },
      )
    : down(
        { x: centerX(old, frame), y: old.bottom - frame.top + 2 },
        { x: centerX(now, frame), y: now.top - frame.top - 2 },
      );
  return parts.join(" ");
}

function centerX(box, frame) {
  return (box.left + box.right) / 2 - frame.left;
}

function centerY(box, frame) {
  return (box.top + box.bottom) / 2 - frame.top;
}

export function linkedPairs(sources) {
  return sources.flatMap((from, index) =>
    from
      .split(",")
      .filter(Boolean)
      .map((old) => [Number(old), index]),
  );
}
