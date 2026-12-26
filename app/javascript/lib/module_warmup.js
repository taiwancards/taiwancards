const HEAVY = /^(maplibre-gl|pmtiles|protomaps-basemaps|trix)$/;
const PARALLEL = 4;

const idle =
  window.requestIdleCallback || ((callback) => setTimeout(callback, 200));

export function modules() {
  const map = document.querySelector('script[type="importmap"]');
  const imports = JSON.parse(map.textContent).imports;

  return Object.entries(imports)
    .filter(([name]) => !HEAVY.test(name))
    .map(([, url]) => url);
}

async function drain(queue) {
  while (queue.length)
    await fetch(queue.shift(), { priority: "low" }).catch(() => {});
}

export function warmModules() {
  if (navigator.connection?.saveData) return;

  idle(() => {
    const queue = modules();
    for (let lane = 0; lane < PARALLEL; lane++) void drain(queue);
  });
}
