// Filled in by `make render-map`.
const MAPTILER_KEY = "__MAPTILER_API_KEY__";

const DATA_URL = "farm_pond_catalog_points.geojson";
const FARMLAND_URL = "coastal_farmland.geojson";
// FMMP_FARMLAND in pond_maps/palette.py
const FARMLAND_COLOR = "#5aae61";
// One step darker than FMMP_GRAZING in ColorBrewer BrBG, to show against dry hills
const GRAZING_COLOR = "#bf812d";
// High enough to see a pond on the satellite imagery
const POND_ZOOM = 17;
const CLUSTER_RADIUS_PX = 50;

// Full names for the catalog's `sources` values
const SOURCE_NAMES = {
  "OWM only": "OmniWaterMask",
  "NWI only": "National Wetlands Inventory",
  both: "OmniWaterMask, National Wetlands Inventory",
};

// Catalog number -> GeoJSON feature as loaded. Rendered features carry
// tile-rounded coordinates, so the card reads the original ones from here.
const pondsByNumber = new Map();

const card = document.getElementById("card");
const cardTitle = document.getElementById("card-title");
const cardFields = document.getElementById("card-fields");

maptilersdk.config.apiKey = MAPTILER_KEY;
const map = new maptilersdk.Map({
  container: "map",
  // Satellite with labels shows the ponds themselves.
  style: maptilersdk.MapStyle.HYBRID,
});

map.on("load", async () => {
  const response = await fetch(DATA_URL);
  const ponds = await response.json();
  for (const feature of ponds.features) {
    pondsByNumber.set(feature.properties.catalog_number, feature);
  }
  map.addSource("ponds", {
    type: "geojson",
    data: ponds,
    cluster: true,
    clusterMaxZoom: 14,
    clusterRadius: CLUSTER_RADIUS_PX,
  });
  map.addSource("farmland", { type: "geojson", data: FARMLAND_URL });
  addLayers();
  map.fitBounds(bounds(ponds.features), { padding: 40 });
});

map.on("click", handleClick);
document.getElementById("card-close").addEventListener("click", closeCard);
for (const layer of ["ponds", "clusters"]) {
  map.on("mouseenter", layer, () => (map.getCanvas().style.cursor = "pointer"));
  map.on("mouseleave", layer, () => (map.getCanvas().style.cursor = ""));
}

function addLayers() {
  // Land use first, so ponds and clusters draw on top. Grazing covers most of
  // the land in large blocks, farmland is small fields: grazing gets the
  // lighter fill, and the narrow farmland outline draws inside the wide
  // grazing one, so shared edges show both colors.
  const grazing = ["==", ["get", "land_use"], "grazing"];
  const farmland = ["==", ["get", "land_use"], "farmland"];
  map.addLayer({
    id: "grazing-fill",
    type: "fill",
    source: "farmland",
    filter: grazing,
    paint: { "fill-color": GRAZING_COLOR, "fill-opacity": 0.15 },
  });
  map.addLayer({
    id: "farmland-fill",
    type: "fill",
    source: "farmland",
    filter: farmland,
    paint: { "fill-color": FARMLAND_COLOR, "fill-opacity": 0.3 },
  });
  map.addLayer({
    id: "grazing-outline",
    type: "line",
    source: "farmland",
    filter: grazing,
    paint: { "line-color": GRAZING_COLOR, "line-width": 6 },
  });
  map.addLayer({
    id: "farmland-outline",
    type: "line",
    source: "farmland",
    filter: farmland,
    paint: { "line-color": FARMLAND_COLOR, "line-width": 2 },
  });
  map.addLayer({
    id: "clusters",
    type: "circle",
    source: "ponds",
    filter: ["has", "point_count"],
    paint: {
      "circle-color": "#636363",
      "circle-radius": ["step", ["get", "point_count"], 12, 10, 16, 50, 20],
      "circle-stroke-color": "#ffffff",
      "circle-stroke-width": 2,
    },
  });
  map.addLayer({
    id: "cluster-count",
    type: "symbol",
    source: "ponds",
    filter: ["has", "point_count"],
    layout: {
      "text-field": ["get", "point_count_abbreviated"],
      "text-font": ["Noto Sans Bold"], // a font the MapTiler style serves
      "text-size": 12,
    },
    paint: { "text-color": "#ffffff" },
  });
  map.addLayer({
    id: "ponds",
    type: "circle",
    source: "ponds",
    filter: ["!", ["has", "point_count"]],
    paint: {
      // ColorBrewer Blues 3, by pond area: under 1,000 m², under 20,000 m², larger
      "circle-color": [
        "step",
        ["get", "area_m2"],
        "#deebf7",
        1000,
        "#9ecae1",
        20000,
        "#3182bd",
      ],
      "circle-radius": 7,
      "circle-stroke-color": "#08306b",
      "circle-stroke-width": 1,
    },
  });
}

function bounds(features) {
  const box = new maptilersdk.LngLatBounds();
  for (const feature of features) {
    box.extend(feature.geometry.coordinates);
  }
  return box;
}

async function handleClick(event) {
  const [pond] = map.queryRenderedFeatures(event.point, { layers: ["ponds"] });
  if (pond) {
    map.easeTo({ center: pond.geometry.coordinates, zoom: POND_ZOOM });
    showCard(pondsByNumber.get(pond.properties.catalog_number));
    return;
  }
  const [cluster] = map.queryRenderedFeatures(event.point, {
    layers: ["clusters"],
  });
  if (cluster) {
    // Fit every pond in the cluster, which the expansion zoom doesn't promise.
    const leaves = await map
      .getSource("ponds")
      .getClusterLeaves(cluster.properties.cluster_id, Infinity);
    map.fitBounds(bounds(leaves), {
      padding: CLUSTER_RADIUS_PX,
      maxZoom: POND_ZOOM,
    });
    return;
  }
  closeCard();
}

function showCard(feature) {
  const properties = feature.properties;
  const [lng, lat] = feature.geometry.coordinates;
  cardTitle.textContent = `Pond ${properties.catalog_number}`;
  const lines = [
    cardLine("Sources", SOURCE_NAMES[properties.sources]),
    cardLine(null, `${Math.round(properties.area_m2).toLocaleString("en-US")} m²`),
    cardLine("NWI type", properties.nwi_type),
    properties.on_stream ? cardLine(null, "On stream") : null,
    properties.review_rating === "unclear" ? cardLine("Pond rating", "unclear") : null,
    cardLine(null, `${lat}, ${lng}`, "coordinates"),
  ];
  // Leave out empty values, label and all.
  cardFields.replaceChildren(...lines.filter((line) => line));
  card.hidden = false;
}

// One card line: bold label, then the value; null when the value is empty.
function cardLine(label, value, className) {
  if (value === "" || value == null) return null;
  const line = document.createElement("p");
  if (className) line.className = className;
  if (label) {
    const term = document.createElement("strong");
    term.textContent = label;
    line.append(term, `: ${value}`);
  } else {
    line.textContent = value;
  }
  return line;
}

function closeCard() {
  card.hidden = true;
}
