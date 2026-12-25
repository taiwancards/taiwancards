export function partAddresses(base, parts) {
  return Array.from({ length: parts }, (_, index) => `${base}${index + 1}`);
}

export async function fetchPart(address) {
  const response = await fetch(address, { headers: { Accept: "text/html" } });
  if (!response.ok) throw new Error(`${address} answered ${response.status}`);

  return response.text();
}
