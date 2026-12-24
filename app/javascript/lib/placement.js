export const START = Object.freeze({ x: 0, y: 0, size: 1, turn: 0 });
export const SIZES = [0.2, 2.5];

const between = (value, low, high) => Math.min(Math.max(value, low), high);
const middle = ([a, b]) => ({ x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 });
const spread = ([a, b]) => ({ x: b.x - a.x, y: b.y - a.y });
const degrees = ({ x, y }) => (Math.atan2(y, x) * 180) / Math.PI;
const around = (turn) => ((((turn + 180) % 360) + 360) % 360) - 180;

export function moved(placement, x, y, bounds) {
  return {
    ...placement,
    x: between(placement.x + x, -bounds.x, bounds.x),
    y: between(placement.y + y, -bounds.y, bounds.y),
  };
}

export function pinched(placement, before, after, bounds) {
  const [from, to] = [middle(before), middle(after)];
  const [old, now] = [spread(before), spread(after)];
  const length = Math.hypot(old.x, old.y);
  const wanted = length ? Math.hypot(now.x, now.y) / length : 1;
  const size = between(placement.size * wanted, ...SIZES);
  const ratio = size / placement.size;
  const turn = degrees(now) - degrees(old);
  const angle = (turn * Math.PI) / 180;
  const arm = { x: placement.x - from.x, y: placement.y - from.y };
  const center = {
    x: to.x + ratio * (arm.x * Math.cos(angle) - arm.y * Math.sin(angle)),
    y: to.y + ratio * (arm.x * Math.sin(angle) + arm.y * Math.cos(angle)),
  };

  return moved(
    { x: 0, y: 0, size, turn: around(placement.turn + turn) },
    center.x,
    center.y,
    bounds,
  );
}
