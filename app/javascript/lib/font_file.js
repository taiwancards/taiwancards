export async function loadFontFile({ url, family, bytes, signal, progress }) {
  const face = new FontFace(
    family,
    await download(url, bytes, signal, progress),
  );
  document.fonts.add(await face.load());
}

async function download(url, bytes, signal, progress) {
  const response = await fetch(url, { signal });
  if (!response.ok) throw new Error(`font answered ${response.status}`);

  const reader = response.body.getReader();
  const file = new Uint8Array(bytes);
  let received = 0;

  while (true) {
    const { done, value } = await reader.read();
    if (done) break;

    file.set(value, received);
    received += value.length;
    progress?.(received / bytes);
  }

  if (received !== bytes) throw new Error(`font has ${received} bytes`);
  return file;
}
