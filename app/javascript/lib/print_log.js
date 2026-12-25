import { csrfToken } from "lib/csrf";

export function logPrint(address, sheet, settings) {
  if (!address) return;

  fetch(address, {
    method: "POST",
    keepalive: true,
    headers: {
      "Content-Type": "application/json",
      "X-CSRF-Token": csrfToken(),
    },
    body: JSON.stringify({ sheet, settings }),
  }).catch(() => {});
}
