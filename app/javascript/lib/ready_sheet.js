export function readyFile({ columns, paper, readings, ready, files }) {
  const same =
    columns.length === ready.length &&
    columns.every((column) => ready.includes(column));

  return (paper === "a4" && same && files[readings]) || null;
}
