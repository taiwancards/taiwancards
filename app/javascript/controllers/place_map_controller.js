import { Controller } from "@hotwired/stimulus";
import { areaKey, openMap } from "lib/taiwan_map";
import { roadFilter } from "lib/taiwan_map_style";

const NEAR = "300px";
const POINT_ZOOM = 12.5;

export default class extends Controller {
  static targets = ["canvas"];
  static values = { settings: Object, places: Array };

  connect() {
    this.active = true;
    this.observer = new IntersectionObserver(
      (entries) => {
        if (!entries.some(({ isIntersecting }) => isIntersecting)) return;
        this.observer.disconnect();
        void this.draw();
      },
      { rootMargin: NEAR },
    );
    this.observer.observe(this.canvasTarget);
  }

  disconnect() {
    this.active = false;
    this.observer.disconnect();
    this.map?.remove();
    this.map = null;
  }

  async draw() {
    try {
      const opened = await openMap(
        this.settingsValue,
        {
          container: this.canvasTarget,
          interactive: false,
          ...this.view,
        },
        () => this.active,
      );
      if (!opened) return;
      this.map = opened.map;
      this.map.addControl(
        new opened.maplibre.AttributionControl({ compact: false }),
        "bottom-right",
      );
      this.mark(opened.maplibre.Marker);
    } catch (error) {
      console.error(error);
      this.element.hidden = true;
    }
  }

  get view() {
    const [first, ...others] = this.placesValue;
    if (others.length === 0 && !first.box) {
      return { center: [first.lng, first.lat], zoom: POINT_ZOOM };
    }
    const corners = this.placesValue.flatMap(({ box, lng, lat }) =>
      box
        ? [
            [box[0], box[1]],
            [box[2], box[3]],
          ]
        : [[lng, lat]],
    );
    const lngs = corners.map(([lng]) => lng);
    const lats = corners.map(([, lat]) => lat);
    return {
      bounds: [
        Math.min(...lngs),
        Math.min(...lats),
        Math.max(...lngs),
        Math.max(...lats),
      ],
      fitBoundsOptions: { padding: 40, maxZoom: POINT_ZOOM },
    };
  }

  mark(Marker) {
    const [first, ...others] = this.placesValue;
    this.placesValue
      .filter(({ box }) => !box)
      .forEach(({ lng, lat }) =>
        new Marker({ color: "#d9480f", scale: 0.8 })
          .setLngLat([lng, lat])
          .addTo(this.map),
      );
    if (others.length > 0) return;
    this.map.once("idle", () => {
      if (!this.map) return;
      if (first.kind === "road") {
        this.map.setFilter("road-chosen", roadFilter(first.text));
        return;
      }
      const key = areaKey(this.map, { ...first, name: first.text });
      if (key) this.map.setFeatureState(key, { chosen: true });
    });
  }
}
