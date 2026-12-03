export async function copyLink(link, clipboard, Item) {
  if (Item && clipboard?.write) {
    try {
      const blob = link.then((url) => new Blob([url], { type: "text/plain" }));
      await clipboard.write([new Item({ "text/plain": blob })]);
      return;
    } catch (error) {
      const failed = await link.then(
        () => false,
        () => true,
      );
      if (failed) throw error;
    }
  }
  await clipboard.writeText(await link);
}
