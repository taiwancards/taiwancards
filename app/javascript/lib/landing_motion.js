export function startLandingMotion(root) {
  const EASE = "cubic-bezier(0.22, 1, 0.36, 1)";
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)");
  const listening = new AbortController();
  const { signal } = listening;
  const observers = [];
  const running = new Set();

  const animate = (element, frames, options) => {
    const animation = element.animate(frames, {
      easing: EASE,
      fill: "backwards",
      ...options,
    });
    running.add(animation);
    const forget = () => running.delete(animation);
    animation.finished.then(forget, forget);
    return animation;
  };

  const once = (elements, enter) => {
    const observer = new IntersectionObserver((entries) => {
      const seen = entries.filter((entry) => entry.isIntersecting);
      seen.forEach((entry, order) => {
        observer.unobserve(entry.target);
        if (!reduced.matches) enter(entry.target, order);
      });
    });
    elements.forEach((element) => observer.observe(element));
    observers.push(observer);
  };

  const fillDots = (card) => {
    card.querySelectorAll("[data-motion-dot]").forEach((dot, order) => {
      animate(
        dot,
        [
          { transform: "scale(0)", opacity: 0 },
          { transform: "scale(1)", opacity: 1 },
        ],
        { duration: 260, delay: 300 + order * 70 },
      );
    });
  };

  const countUp = (element) => {
    const text = element.textContent;
    const final = Number(text.replace(/\D/g, ""));
    const separator = text.trim().match(/\d(\D)\d/)?.[1] ?? "";
    const written = (value) =>
      String(value).replace(/\B(?=(\d{3})+$)/g, separator);
    const began = performance.now();
    const step = (now) => {
      const part = Math.min(Math.max(now - began, 0) / 1200, 1);
      if (part === 1 || signal.aborted) {
        element.textContent = text;
        return;
      }
      element.textContent = written(Math.round(final * (1 - (1 - part) ** 3)));
      requestAnimationFrame(step);
    };
    step(began);
  };

  const riseTile = (tile, order) => {
    animate(
      tile,
      [
        { transform: "translateY(16px)", opacity: 0 },
        { transform: "none", opacity: 1 },
      ],
      { duration: 500, delay: order * 80 },
    );
  };

  const startShowcase = (card) => {
    const RAW = 800;
    const APART = 900;
    const READINGS = RAW + 500;
    const MEANING = READINGS + 600;
    const WORDS = MEANING + 800;
    const EACH = 500;
    const REST = 5200;

    const stage = card.querySelector("[data-motion-stage]");
    const toggle = card.querySelector("[data-motion-toggle]");
    const radios = [...card.querySelectorAll("input[type=radio]")];
    const bars = [...card.querySelectorAll("[data-motion-bar]")];
    const panels = [...card.querySelectorAll("[data-motion-passage]")];

    let current = Math.max(
      radios.findIndex((radio) => radio.checked),
      0,
    );
    let mode = "auto";
    let reveal = [];
    let clock = null;
    let width = window.innerWidth;
    const away = new Set(["offscreen"]);
    const reading = new Set();

    const glyphsOf = (line) => {
      const walker = document.createTreeWalker(line, NodeFilter.SHOW_TEXT);
      const loose = [];
      while (walker.nextNode()) {
        const node = walker.currentNode;
        if (node.data.trim() === "") continue;
        if (node.parentElement.closest("ruby, [data-motion-glyph]")) continue;
        loose.push(node);
      }
      loose.forEach((node) => {
        const glyph = document.createElement("span");
        glyph.dataset.motionGlyph = "";
        glyph.style.display = "inline-block";
        node.replaceWith(glyph);
        glyph.append(node);
      });
      return [...line.querySelectorAll("ruby > .base, [data-motion-glyph]")];
    };

    const packed = (glyphs) => {
      const boxes = glyphs.map((glyph) => glyph.getBoundingClientRect());
      let cursor = 0;
      return boxes.map((box, at) => {
        if (at === 0 || box.left < boxes[at - 1].left) cursor = box.left;
        const shift = cursor - box.left;
        cursor += box.width;
        return shift;
      });
    };

    const wordLinks = (panel) => [...panel.querySelectorAll("a[data-word]")];

    const settle = () => {
      reveal.forEach((animation) => animation.cancel());
      reveal = [];
      panels.flatMap(wordLinks).forEach((link) => (link.style.color = ""));
    };

    const lightUp = (panel) => {
      const rows = [...panel.querySelectorAll("div[data-word]")];
      rows.forEach((row, order) => {
        const timing = { duration: 450, delay: WORDS + order * EACH };
        wordLinks(panel)
          .filter((link) => link.dataset.word === row.dataset.word)
          .forEach((link) => {
            const mark = link.querySelector("[data-motion-light]");
            link.style.color = "var(--foreground)";
            const lit = animate(
              mark,
              [
                { opacity: 0, transform: "scale(0.9)" },
                { opacity: 1, transform: "none" },
              ],
              timing,
            );
            const due = animate(row, [{}, {}], {
              duration: 1,
              delay: timing.delay + 120,
            });
            due.finished.then(
              () => (link.style.color = ""),
              () => {},
            );
            reveal.push(lit, due);
          });
        reveal.push(
          animate(
            row,
            [
              { opacity: 0, transform: "translateX(14px)" },
              { opacity: 1, transform: "none" },
            ],
            timing,
          ),
        );
      });
      return WORDS + rows.length * EACH;
    };

    const fade = (element, duration, delay = 0) =>
      reveal.push(
        animate(element, [{ opacity: 0 }, { opacity: 1 }], { duration, delay }),
      );

    const play = (panel) => {
      settle();
      const line = panel.querySelector("[data-motion-line]");
      const glyphs = glyphsOf(line);
      const shifts = packed(glyphs);

      fade(line, 300);
      glyphs.forEach((glyph, at) => {
        reveal.push(
          animate(
            glyph,
            [
              { transform: `translateX(${shifts[at]}px)` },
              { transform: "none" },
            ],
            { duration: APART, delay: RAW },
          ),
        );
      });
      line.querySelectorAll("rt").forEach((text) => fade(text, 500, READINGS));
      line
        .querySelectorAll("[data-motion-chip]")
        .forEach((chip) => fade(chip, 500, RAW + 300));
      panel
        .querySelectorAll("[data-motion-after]")
        .forEach((text, order) => fade(text, 500, MEANING + order * 200));
      return lightUp(panel) + 200;
    };

    const sync = () => {
      const frozen = away.size > 0;
      reveal.forEach((animation) => {
        if (animation.playState === "finished") return;
        if (frozen) animation.pause();
        else animation.play();
      });
      if (!clock) return;
      if (frozen || reading.size > 0) clock.pause();
      else clock.play();
    };

    const stopClock = () => {
      const stopped = clock;
      clock = null;
      stopped?.cancel();
    };

    const show = (index) => {
      stopClock();
      current = (index + panels.length) % panels.length;
      radios[current].checked = true;
      panels.forEach((panel, at) => (panel.inert = at !== current));
      if (reduced.matches) return settle();

      const spoken = play(panels[current]);
      if (mode === "auto") {
        const turn = animate(
          bars[current],
          [{ transform: "scaleX(0)" }, { transform: "scaleX(1)" }],
          { duration: spoken + REST, easing: "linear" },
        );
        clock = turn;
        turn.finished.then(
          () => {
            if (clock === turn) show(current + 1);
          },
          () => {},
        );
      }
      sync();
    };

    const label = () => {
      const playing = mode === "auto";
      const { pause, play: resume } = toggle.dataset;
      toggle.setAttribute("aria-label", playing ? pause : resume);
      toggle.querySelector("[data-motion-pause]").hidden = !playing;
      toggle.querySelector("[data-motion-play]").hidden = playing;
    };

    const takeOver = () => {
      mode = "manual";
      stopClock();
      label();
    };

    const choose = (index) => {
      takeOver();
      show(index);
    };

    const on = (target, name, handler, options = {}) =>
      target.addEventListener(name, handler, { signal, ...options });

    radios.forEach((radio, index) =>
      on(radio, "change", () => {
        if (radio.checked) choose(index);
      }),
    );

    on(toggle, "click", () => {
      if (mode === "auto") {
        takeOver();
        settle();
        return;
      }
      mode = "auto";
      reading.clear();
      label();
      show(current);
    });

    on(stage, "pointerenter", (event) => {
      if (event.pointerType === "touch") return;
      reading.add("hover");
      sync();
    });
    on(stage, "pointerleave", () => {
      reading.delete("hover");
      sync();
    });
    on(card, "focusin", (event) => {
      if (event.target === toggle) return;
      if (!event.target.matches(":focus-visible")) return;
      reading.add("focus");
      sync();
    });
    on(card, "focusout", () => {
      reading.delete("focus");
      sync();
    });

    let touch = null;
    let swiped = false;
    on(stage, "pointerdown", (event) => {
      swiped = false;
      if (event.pointerType !== "touch" || !event.isPrimary) return;
      touch = { x: event.clientX, y: event.clientY };
    });
    on(stage, "pointercancel", () => (touch = null));
    on(stage, "pointerup", (event) => {
      if (!touch) return;
      const across = event.clientX - touch.x;
      const down = event.clientY - touch.y;
      touch = null;
      swiped = Math.abs(across) > 40 && Math.abs(across) > Math.abs(down) * 1.5;
      if (swiped) choose(current + (across < 0 ? 1 : -1));
      else takeOver();
    });
    on(
      stage,
      "click",
      (event) => {
        if (!swiped) return;
        swiped = false;
        event.preventDefault();
        event.stopPropagation();
      },
      { capture: true },
    );

    on(document, "visibilitychange", () => {
      if (document.hidden) away.add("hidden");
      else away.delete("hidden");
      sync();
    });
    on(window, "resize", () => {
      if (window.innerWidth === width) return;
      width = window.innerWidth;
      settle();
    });

    const seen = new IntersectionObserver(
      (entries) => {
        if (entries.at(-1).isIntersecting) away.delete("offscreen");
        else away.add("offscreen");
        sync();
      },
      { rootMargin: "-25% 0px" },
    );
    seen.observe(stage);
    observers.push(seen);

    const adapt = () => {
      toggle.classList.toggle("invisible", reduced.matches);
      mode = reduced.matches ? "manual" : "auto";
      label();
      show(current);
    };
    on(reduced, "change", adapt);
    adapt();
  };

  once(root.querySelectorAll("[data-motion-dots]"), fillDots);
  once(root.querySelectorAll("[data-motion-count]"), countUp);
  once(root.querySelectorAll("[data-motion-tile]"), riseTile);

  const showcase = root.querySelector("[data-motion-showcase]");
  if (showcase) startShowcase(showcase);

  return () => {
    listening.abort();
    observers.forEach((observer) => observer.disconnect());
    running.forEach((animation) => animation.cancel());
  };
}
