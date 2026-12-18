// The map of air alerts on Ukraine's page (components/ukraine/AlertMap.astro), drawn as the site is built from the app's
// own map, so both show one Ukraine: its raions, its oblasts' borders and its cities, as SVG paths small enough to be a
// part of the page. The alerts on it are an example, written down below.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

export type Point = [number, number];

/** What the map reads of a TopoJSON: borders as arcs of steps on a grid, each once, and shapes that name their arcs. */
export interface Topology {
  transform: { scale: Point; translate: Point };
  arcs: Point[][];
  objects: {
    raions: { geometries: ({ type: 'Polygon'; id: string; arcs: number[][] } | { type: 'MultiPolygon'; id: string; arcs: number[][][] })[] };
    capitals: { geometries: { coordinates: Point; properties: { name: string; side: string } }[] };
  };
}

/** The app's map (Packages/Features/AirAlerts), whose credit the page gives. */
export function loadTopology(): Topology {
  const path = '../Packages/Features/AirAlerts/Sources/Resources/Map/ukraine.topojson';
  return JSON.parse(readFileSync(resolve(process.cwd(), path), 'utf8'));
}

/** `points` without those that lie within `tolerance` of the line that is left (Douglas–Peucker). */
export function simplify(points: readonly Point[], tolerance: number): Point[] {
  const [first, last] = [points[0], points.at(-1)];
  if (!first || !last || points.length < 3) return [...points];
  const [dx, dy] = [last[0] - first[0], last[1] - first[1]];
  const length = Math.hypot(dx, dy);
  let farthest = 0;
  let at = 0;
  points.forEach(([x, y], index) => {
    // From the line through the ends or, in a ring, whose ends are one place, from that place.
    const distance = length ? Math.abs(dy * (x - first[0]) - dx * (y - first[1])) / length : Math.hypot(x - first[0], y - first[1]);
    if (distance > farthest) [farthest, at] = [distance, index];
  });
  if (farthest <= tolerance) return [first, last];
  return [...simplify(points.slice(0, at + 1), tolerance).slice(0, -1), ...simplify(points.slice(at), tolerance)];
}

/** A line as a path, on whole units: where it starts, then its steps, shorter than places. Places are rounded, not
 * steps, so a border is the same line in both its neighbours. */
function pathOf(points: readonly Point[], isRing = false): string {
  const places = points.map(([x, y]) => [Math.round(x), Math.round(y)] as const);
  if (isRing) places.pop();
  let [x, y] = places[0] ?? [0, 0];
  let d = `M${x} ${y}l`;
  let isFirst = true;
  for (const [nextX, nextY] of places) {
    if (nextX === x && nextY === y) continue;
    for (const move of [nextX - x, nextY - y]) {
      // A minus parts two numbers by itself.
      d += isFirst || move < 0 ? move : ` ${move}`;
      isFirst = false;
    }
    [x, y] = [nextX, nextY];
  }
  if (isFirst) return '';
  return isRing ? `${d}z` : d;
}

export interface City {
  name: string;
  /** The side of its dot the name goes to, as on the app's map. */
  side: string;
  x: number;
  y: number;
}

export interface DrawnMap {
  width: number;
  height: number;
  raions: { id: string; d: string }[];
  /** The borders between oblasts. */
  borders: string;
  cities: City[];
  /** The border of one oblast, by its code. */
  outline: (oblast: string) => string;
}

/** Room around the land for the outlines. */
const margin = 14;

/** An oblast's code begins its raions': UA53 is Poltava oblast, UA5308 Poltava raion. */
const oblastOf = (raion: string) => raion.slice(0, 4);

export function drawMap(topology: Topology, { width, tolerance }: { width: number; tolerance: number }): DrawnMap {
  const { scale, translate } = topology.transform;
  const { raions, capitals } = topology.objects;
  // The map's grid counts north up, the picture down.
  const place = ([x, y]: Point): Point => [x * scale[0] + translate[0], -(y * scale[1] + translate[1])];
  const lines = topology.arcs.map((steps) => {
    let [x, y] = [0, 0];
    return steps.map(([dx, dy]) => place([(x += dx), (y += dy)]));
  });
  const bounds = (axis: 0 | 1) => {
    const all = lines.flat().map((point) => point[axis]);
    return all.reduce(([low, high], n) => [Math.min(low, n), Math.max(high, n)], [Infinity, -Infinity]) as Point;
  };
  const [[left, right], [top, bottom]] = [bounds(0), bounds(1)];
  const zoom = (width - margin * 2) / (right - left);
  const fit = ([x, y]: Point): Point => [(x - left) * zoom + margin, (y - top) * zoom + margin];

  // Each border is simplified once, so the raions on its two sides never part.
  const arcs = lines.map((line) => simplify(line.map(fit), tolerance));
  const ringOf = (indexes: readonly number[]) =>
    indexes.flatMap((index, n) => {
      // ~index walks an arc from its end. Each arc begins where the last one ended.
      const arc = (index < 0 ? arcs[~index]?.toReversed() : arcs[index]) ?? [];
      return n === 0 ? arc : arc.slice(1);
    });

  /** The oblasts on each arc's sides: two for a border between raions, one for the country's. */
  const sides = arcs.map((): string[] => []);
  const shapes = raions.geometries.map((geometry) => {
    const rings = geometry.type === 'Polygon' ? geometry.arcs : geometry.arcs.flat();
    for (const index of rings.flat()) sides[index < 0 ? ~index : index]?.push(oblastOf(geometry.id));
    // An islet smaller than the tolerance folds to a line, and is left out.
    const d = rings.map(ringOf).filter((ring) => ring.length > 3).map((ring) => pathOf(ring, true));
    return { id: geometry.id, d: d.join('') };
  });
  const border = (isPart: (oblasts: readonly string[]) => boolean) =>
    arcs.flatMap((arc, index) => (isPart(sides[index] ?? []) ? pathOf(arc) : [])).join('');

  return {
    width,
    height: Math.round((bottom - top) * zoom + margin * 2),
    raions: shapes,
    borders: border(([one, other]) => other !== undefined && one !== other),
    cities: capitals.geometries.map(({ coordinates, properties }) => {
      const [x, y] = fit(place(coordinates));
      return { ...properties, x: Math.round(x), y: Math.round(y) };
    }),
    outline: (oblast) => border((oblasts) => oblasts.includes(oblast) && oblasts[0] !== oblasts[1]),
  };
}

/** The app's levels: drones, missiles, a day or more; `part`, an alert over a part of the raion, is hatched. */
export type AlertLevel = 'yellow' | 'red' | 'day' | 'part';

/** The oblast the page's example lives in: Poltava oblast, outlined as the app outlines the person's own. */
export const ownOblast = 'UA53';

/** The example's alerts: over an oblast, or over a raion, whose own level counts first. They are the moment the page's
 * first picture and preview image show, from the app's tests (Packages/Features/AirAlerts/Fixtures/siren-alerts-2.json):
 * red over Poltava raion, where the page's hromada is, and yellow over the rest of its oblast. */
const alerts: Readonly<Record<string, AlertLevel>> = {
  UA44: 'day', // Luhansk oblast
  UA01: 'day', // Crimea
  UA85: 'day', // Sevastopol
  UA14: 'red', // Donetsk oblast
  UA6302: 'red', // Kharkiv oblast, by raion
  UA6304: 'red',
  UA6306: 'red',
  UA6310: 'red',
  UA6312: 'red',
  UA1208: 'part', // Dnipropetrovsk oblast, by raion
  UA1214: 'red',
  UA5308: 'red', // Poltava raion
  UA53: 'yellow', // the rest of Poltava oblast
  UA5904: 'yellow', // Sumy oblast, by raion
  UA5908: 'yellow',
  UA5910: 'yellow',
  UA7102: 'yellow', // Cherkasy oblast, by raion
  UA7104: 'yellow',
  UA7108: 'yellow',
  UA7402: 'yellow', // Chernihiv oblast, by raion
  UA7404: 'yellow',
  UA7406: 'yellow',
  UA7410: 'yellow',
  UA3210: 'yellow', // Kyiv oblast, its north
};

/** The entry that speaks for a raion: its own, else its oblast's. */
const alertOver = (raion: string) => [raion, oblastOf(raion)].find((code) => code in alerts);

export function levelOf(raion: string): AlertLevel | null {
  const code = alertOver(raion);
  return code === undefined ? null : (alerts[code] ?? null);
}

export interface AlertArea {
  /** The oblast's or the raion's code. */
  code: string;
  level: AlertLevel;
  /** When it takes its colour, 0 to 1: the east first. */
  wave: number;
  d: string;
}

/** The map the page shows: the land without alerts in one path, each alert's area in a path of its own. */
export function ukraineMap(topology: Topology) {
  const { raions, cities, outline, ...map } = drawMap(topology, { width: 2400, tolerance: 2 });
  const areas = Object.entries(alerts).map(([code, level]): AlertArea => {
    const d = raions.filter((raion) => alertOver(raion.id) === code).map((raion) => raion.d);
    // Its rings' starts are enough to tell how far east it lies.
    const starts = [...d.join('').matchAll(/M(\d+)/g)].map(([, x]) => Number(x));
    const middle = starts.reduce((sum, x) => sum + x, 0) / starts.length;
    return { code, level, wave: Number((1 - middle / map.width).toFixed(2)), d: d.join('') };
  });
  return {
    ...map,
    raions: raions.length,
    calm: raions.filter((raion) => levelOf(raion.id) === null).map((raion) => raion.d).join(''),
    areas,
    own: outline(ownOblast),
    cities,
  };
}
