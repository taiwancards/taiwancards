import "@hotwired/turbo-rails";
import { Application } from "@hotwired/stimulus";
import { lazyLoadControllersFrom } from "@hotwired/stimulus-loading";

lazyLoadControllersFrom("controllers", Application.start());

const warm = () =>
  import("lib/module_warmup").then(({ warmModules }) => warmModules());

if (document.readyState === "complete") warm();
else window.addEventListener("load", warm, { once: true });
