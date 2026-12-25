const KEY = "sign-in-started";
const LOGIN = /^\/[a-z]{2}\/login(\/|$)/;

export function followSignIn() {
  try {
    if (LOGIN.test(window.location.pathname)) {
      sessionStorage.setItem(KEY, "1");
      return;
    }
    if (!sessionStorage.getItem(KEY)) return;

    sessionStorage.removeItem(KEY);
    if (!document.querySelector('meta[name="csrf-token"]'))
      window.location.reload();
  } catch {}
}
