import "@hotwired/turbo-rails";
import { Application } from "@hotwired/stimulus";
import { lazyLoadControllersFrom } from "@hotwired/stimulus-loading";
import { followSignIn } from "lib/signed_in_return";

lazyLoadControllersFrom("controllers", Application.start());

document.addEventListener("turbo:frame-missing", (event) => {
  if (event.target.loading === "lazy") event.preventDefault();
});

document.addEventListener("turbo:load", followSignIn);

const warm = () =>
  import("lib/module_warmup").then(({ warmModules }) => warmModules());

if (document.readyState === "complete") void warm();
else window.addEventListener("load", warm, { once: true });
