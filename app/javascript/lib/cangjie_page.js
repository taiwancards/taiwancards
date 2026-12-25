const pages = new WeakMap();
const EMPTY = { chars: {}, confusables: [], rules: {}, labels: {}, keys: {} };

function build(source) {
  const data = { ...EMPTY, ...JSON.parse(source?.textContent || "{}") };
  const mates = new Map(
    Object.values(data.chars)
      .filter((entry) => entry.mates?.length > 1)
      .map((entry) => [entry.codes[0], entry.mates]),
  );

  return {
    ...data,
    entry: (char) => data.chars[char] || { codes: [] },
    mates: (code) => mates.get(code) || [],
    label: (key, values = {}) =>
      Object.entries(values).reduce(
        (text, [name, value]) => text.replaceAll(`%{${name}}`, value),
        data.labels[key] || "",
      ),
    radical: (key) => data.keys[key] || key,
  };
}

export function cangjiePage() {
  const source = document.getElementById("cangjie-data");
  if (!source) return build(null);
  if (!pages.has(source)) pages.set(source, build(source));
  return pages.get(source);
}
