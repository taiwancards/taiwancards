import { Controller } from "@hotwired/stimulus";
import { escapeHtml } from "lib/html";
import {
  ageReading,
  HAN_NAME,
  PINYIN_SYLLABLE,
  parseReadings,
  readingHtml,
  rubyHtml,
  suggestReading,
  ZHUYIN_SYLLABLE,
} from "lib/mandarin_reading";

const STORAGE_KEY = "course-persona";
const NAME_LIMIT = 40;
const AGE_RANGE = [1, 120];
const COUNTRY_CODE = /^[A-Z]{2}$/;
const MANDARIN = "zh";
const WORD_CLASSES = "cursor-pointer rounded transition-colors";
const countryLists = new Map();
const readingTables = new Map();
const fallbacks = new WeakMap();

function cleanedReading(name, raw) {
  if (!HAN_NAME.test(name) || !Array.isArray(raw)) return null;
  if (raw.length !== [...name].length) return null;
  const reading = raw.map((entry) => ({
    zhuyin: String(entry?.zhuyin || ""),
    pinyin: String(entry?.pinyin || ""),
  }));
  const valid = reading.every(
    ({ zhuyin, pinyin }) =>
      ZHUYIN_SYLLABLE.test(zhuyin) && PINYIN_SYLLABLE.test(pinyin),
  );
  return valid ? reading : null;
}

function cleaned(raw) {
  if (!raw || typeof raw !== "object") return null;
  const name = String(raw.name || "")
    .trim()
    .slice(0, NAME_LIMIT);
  const country = COUNTRY_CODE.test(raw.country || "") ? raw.country : "";
  const number = Number.parseInt(raw.age, 10);
  const age =
    number >= AGE_RANGE[0] && number <= AGE_RANGE[1] ? String(number) : "";
  if (!name && !country && !age) return null;
  const reading = cleanedReading(name, raw.reading);
  return reading ? { name, country, age, reading } : { name, country, age };
}

function loadPersona() {
  try {
    return cleaned(JSON.parse(localStorage.getItem(STORAGE_KEY) || "null"));
  } catch {
    return null;
  }
}

function storePersona(persona) {
  try {
    if (persona) localStorage.setItem(STORAGE_KEY, JSON.stringify(persona));
    else localStorage.removeItem(STORAGE_KEY);
  } catch {}
}

function takeNameFromAddress() {
  const fragment = new URLSearchParams(window.location.hash.slice(1));
  if (!fragment.has("name")) return "";
  const { pathname, search } = window.location;
  window.history.replaceState(window.history.state, "", pathname + search);
  return fragment.get("name").trim();
}

function adoptName(name) {
  if (!name) return null;
  const persona = cleaned({ ...loadPersona(), name, reading: null });
  storePersona(persona);
  return persona;
}

function fetchJson(cache, url, empty) {
  if (!cache.has(url)) {
    const request = fetch(url, { headers: { Accept: "application/json" } })
      .then((response) => {
        if (!response.ok) throw new Error(response.status);
        return response.json();
      })
      .catch(() => {
        cache.delete(url);
        return empty;
      });
    cache.set(url, request);
  }
  return cache.get(url);
}

function capitalized(text) {
  return text ? text.charAt(0).toLocaleUpperCase() + text.slice(1) : text;
}

export default class extends Controller {
  static targets = [
    "slot",
    "panel",
    "name",
    "country",
    "age",
    "summary",
    "opener",
    "readingRow",
    "reading",
  ];
  static values = {
    state: { type: String, default: "empty" },
    countriesUrl: String,
    readingsUrl: String,
    rubyClass: { type: String, default: "zy-right" },
    locale: String,
    openLabel: String,
    editLabel: String,
  };

  connect() {
    this.countries = new Map();
    this.draftReading = null;
    const adopted = adoptName(takeNameFromAddress());
    this.persona = loadPersona() || adopted;
    this.openerTargets.forEach((opener) => (opener.hidden = false));
    this.stateValue = this.settledState();
    this.onStorage = (event) => {
      if (event.key !== STORAGE_KEY) return;
      this.persona = loadPersona();
      if (this.stateValue !== "editing") this.stateValue = this.settledState();
      this.render();
    };
    window.addEventListener("storage", this.onStorage);
    this.render();
    if (this.persona?.country) void this.loadCountries();
    void this.completeReading();
  }

  disconnect() {
    window.removeEventListener("storage", this.onStorage);
  }

  stateValueChanged(state, previous) {
    if (!this.hasPanelTarget || previous === undefined) return;
    if (state === "editing") this.openPanel();
    else this.closePanel();
  }

  edit(event) {
    if (event.currentTarget.dataset.personaState === "filled") return;
    event.preventDefault();
    this.fillForm();
    void this.loadCountries();
    this.stateValue = "editing";
  }

  save(event) {
    event.preventDefault();
    const name = this.hasNameTarget ? this.nameTarget.value : "";
    this.persona = cleaned({
      name,
      country: this.hasCountryTarget ? this.countryTarget.value : "",
      age: this.hasAgeTarget ? this.ageTarget.value : "",
      reading: this.draftFor(name.trim()),
    });
    storePersona(this.persona);
    this.stateValue = this.settledState();
    this.render();
    void this.completeReading();
  }

  clear(event) {
    event.preventDefault();
    this.persona = null;
    storePersona(null);
    this.fillForm();
    this.stateValue = "empty";
    this.render();
  }

  cancel() {
    if (this.stateValue === "editing") this.stateValue = this.settledState();
  }

  nameChanged() {
    this.draftReading = null;
    void this.showReadingChoice();
  }

  pickReading(event) {
    const index = Number(event.currentTarget.dataset.index);
    const [zhuyin, pinyin] = event.currentTarget.value.split(" ");
    if (!this.draftReading?.[index]) return;
    this.draftReading[index] = { zhuyin, pinyin };
  }

  settledState() {
    return this.persona ? "filled" : "empty";
  }

  draftFor(name) {
    if (!HAN_NAME.test(name) || !this.draftReading) return null;
    return this.draftName === name ? this.draftReading : null;
  }

  async loadCountries() {
    if (this.countries.size > 0 || !this.countriesUrlValue) return;
    const list = await fetchJson(countryLists, this.countriesUrlValue, []);
    this.countries = new Map(list.map((country) => [country.code, country]));
    this.fillCountryOptions(list);
    this.render();
  }

  async loadReadings() {
    if (!this.readingsUrlValue) return null;
    if (!this.readings) {
      const table = await fetchJson(readingTables, this.readingsUrlValue, {});
      this.readings = parseReadings(table);
    }
    return this.readings;
  }

  async completeReading() {
    const name = this.persona?.name || "";
    if (!HAN_NAME.test(name) || this.persona.reading) return;
    const readings = await this.loadReadings();
    const reading = readings && suggestReading(name, readings);
    if (!reading || this.persona?.name !== name || this.persona.reading) return;
    this.persona = cleaned({ ...this.persona, reading });
    storePersona(this.persona);
    this.render();
  }

  async showReadingChoice() {
    if (!this.hasReadingRowTarget || !this.hasNameTarget) return;
    const name = this.nameTarget.value.trim();
    if (!HAN_NAME.test(name)) {
      this.readingRowTarget.hidden = true;
      this.draftReading = null;
      return;
    }
    const readings = await this.loadReadings();
    if (this.nameTarget.value.trim() !== name) return;
    const kept =
      this.persona?.name === name
        ? cleanedReading(name, this.persona.reading)
        : null;
    const reading = kept || (readings && suggestReading(name, readings));
    if (!reading) {
      this.readingRowTarget.hidden = true;
      this.draftReading = null;
      return;
    }
    this.draftName = name;
    this.draftReading = reading.map((pick) => ({ ...pick }));
    this.renderReadingChoice(name, readings);
    this.readingRowTarget.hidden = false;
  }

  renderReadingChoice(name, readings) {
    const cells = [...name].map((char, index) => {
      const chosen = this.draftReading[index];
      const options = readings?.get(char) || [chosen];
      const known = options.some(
        (option) =>
          option.zhuyin === chosen.zhuyin && option.pinyin === chosen.pinyin,
      );
      const list = known ? options : [chosen, ...options];
      const cell = document.createElement("label");
      cell.className =
        "flex min-w-0 flex-col items-center gap-1 rounded-lg border border-border px-2 py-1";
      const glyph = document.createElement("span");
      glyph.className = "text-2xl leading-none";
      glyph.textContent = char;
      cell.append(glyph);
      if (list.length > 1) {
        const select = document.createElement("select");
        select.className =
          "min-h-11 rounded-md border border-border bg-background px-1 text-sm mouse:min-h-8";
        select.dataset.index = String(index);
        select.dataset.action = "change->persona#pickReading";
        select.setAttribute("aria-label", char);
        list.forEach((option) => {
          const value = `${option.zhuyin} ${option.pinyin}`;
          const element = new Option(
            `${option.zhuyin} · ${option.pinyin}`,
            value,
          );
          element.selected =
            option.zhuyin === chosen.zhuyin && option.pinyin === chosen.pinyin;
          select.append(element);
        });
        cell.append(select);
      } else {
        const text = document.createElement("span");
        text.className = "text-sm text-muted-foreground";
        text.textContent = `${chosen.zhuyin} · ${chosen.pinyin}`;
        cell.append(text);
      }
      return cell;
    });
    this.readingTarget.replaceChildren(...cells);
  }

  fillCountryOptions(list) {
    if (!this.hasCountryTarget) return;
    const groups = new Map(
      [...this.countryTarget.querySelectorAll("optgroup[data-group]")].map(
        (group) => [group.dataset.group, group],
      ),
    );
    groups.forEach((group) => group.replaceChildren());
    list.forEach((country) => {
      const group = groups.get(country.group);
      if (group)
        group.append(new Option(capitalized(country.name), country.code));
    });
    groups.forEach((group) => (group.hidden = group.children.length === 0));
    this.countryTarget.value = this.persona?.country || "";
  }

  fillForm() {
    if (this.hasNameTarget) this.nameTarget.value = this.persona?.name || "";
    if (this.hasAgeTarget) this.ageTarget.value = this.persona?.age || "";
    if (this.hasCountryTarget)
      this.countryTarget.value = this.persona?.country || "";
    this.draftReading = null;
    void this.showReadingChoice();
  }

  openPanel() {
    const panel = this.panelTarget;
    if (panel instanceof HTMLDialogElement) {
      if (!panel.open) panel.showModal();
    } else {
      panel.hidden = false;
    }
    if (this.hasNameTarget) this.nameTarget.focus();
  }

  closePanel() {
    const panel = this.panelTarget;
    if (panel instanceof HTMLDialogElement) {
      if (panel.open) panel.close();
    } else {
      panel.hidden = true;
    }
  }

  render() {
    this.slotTargets.forEach((slot) => this.renderSlot(slot));
    const filled = this.stateValue !== "empty" && this.persona;
    this.summaryTargets.forEach((summary) => {
      summary.textContent = filled
        ? this.summaryText()
        : summary.dataset.personaEmptyText;
    });
    this.openerTargets.forEach((opener) => {
      opener.textContent = this.persona
        ? this.editLabelValue
        : this.openLabelValue;
    });
  }

  renderSlot(slot) {
    if (!fallbacks.has(slot)) fallbacks.set(slot, slot.innerHTML);
    const html = this.persona ? this.htmlFor(slot) : "";
    const interactive = (slot.dataset.action || "").includes("persona#edit");
    slot.innerHTML = html || fallbacks.get(slot);
    slot.dataset.personaState = html ? "filled" : "empty";
    if (interactive && html) {
      slot.removeAttribute("role");
      slot.removeAttribute("tabindex");
    } else if (interactive) {
      slot.setAttribute("role", "button");
      slot.setAttribute("tabindex", "0");
    }
  }

  htmlFor(slot) {
    const { personaSlot: name, personaLang: lang } = slot.dataset;
    if (lang === MANDARIN) {
      if (name === "name") return this.mandarinName(slot);
      if (name === "age") return this.mandarinAge(slot);
      if (name === "country") return this.mandarinCountry(slot);
      return "";
    }
    const value = this.interfaceText(slot);
    return escapeHtml(slot.dataset.personaOpening ? capitalized(value) : value);
  }

  interfaceText(slot) {
    const {
      personaSlot: name,
      personaForm: form,
      personaLang: lang,
    } = slot.dataset;
    if (name === "name") return this.persona.name;
    if (name === "age") return this.persona.age;
    if (name === "country") return this.countryText(lang, form);
    return "";
  }

  mandarinName(slot) {
    const { name, reading } = this.persona;
    if (!name) return "";
    return this.mandarinText(
      slot,
      name,
      reading?.map((pick) => pick.zhuyin),
      reading ? reading.map((pick) => pick.pinyin).join(" ") : "",
    );
  }

  mandarinAge(slot) {
    if (!this.persona.age) return "";
    const age = ageReading(Number(this.persona.age));
    return this.mandarinText(slot, age.text, age.zhuyin, age.pinyin);
  }

  mandarinCountry(slot) {
    const country = this.countries.get(this.persona.country);
    if (!country?.zh) return "";
    const zhuyin = country.zhuyin ? country.zhuyin.split(" ") : null;
    const html = this.mandarinText(slot, country.zh, zhuyin, country.pinyin);
    if (
      slot.dataset.personaLayer ||
      !slot.dataset.personaRuby ||
      !country.token
    )
      return html;
    const token = escapeHtml(JSON.stringify(country.token));
    const id = escapeHtml(country.token.lexemeId || "");
    return `<span class="${WORD_CLASSES} hover:bg-primary/10" data-analyzer-target="word" data-token="${token}" data-lexeme-id="${id}" data-action="click->analyzer#open">${html}</span>`;
  }

  mandarinText(slot, text, zhuyin, pinyin) {
    const layer = slot.dataset.personaLayer;
    if (layer === "zhuyin")
      return readingHtml(zhuyin ? zhuyin.join(" ") : text);
    if (layer === "pinyin") return readingHtml(pinyin || text);
    if (slot.dataset.personaRuby && zhuyin)
      return rubyHtml(text, zhuyin, this.rubyClassValue);
    return escapeHtml(text);
  }

  countryText(lang, form) {
    const country = this.countries.get(this.persona.country);
    if (!country) return "";
    if (lang !== this.localeValue) return form ? "" : country.en || "";
    return (form ? country[form] : country.name) || "";
  }

  summaryText() {
    const country = this.countries.get(this.persona.country);
    return [
      this.persona.name,
      country && capitalized(country.name),
      this.persona.age,
    ]
      .filter(Boolean)
      .join(" · ");
  }
}
