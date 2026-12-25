import { gzipSync } from 'node:zlib';
import { describe, expect, it } from 'vitest';
import { drawMap, levelOf, loadTopology, simplify, ukraineMap, type Topology } from './ukraine-map';

/** Each line a path draws, and whether it closes into a ring. The map writes a line as a start and its steps, so this
 * walks them. */
function lines(d: string): { points: [number, number][]; isRing: boolean }[] {
  return [...d.matchAll(/M([^Ml]+)l([^Mz]*)(z?)/g)].map(([, start = '', steps = '', close]) => {
    const numbers = (text: string) => (text.match(/-?\d+/g) ?? []).map(Number);
    let [x = 0, y = 0] = numbers(start);
    const points: [number, number][] = [[x, y]];
    const moves = numbers(steps);
    for (let i = 0; i < moves.length; i += 2) {
      x += moves[i] ?? 0;
      y += moves[i + 1] ?? 0;
      points.push([x, y]);
    }
    return { points, isRing: close === 'z' };
  });
}

/** Every place a path goes through, line by line. */
const walk = (d: string) => lines(d).map((line) => line.points);

/** A path's steps, each as the two places it joins, in either order, a ring's closing step too: so a border is the same
 * edges in both its raions, whichever way each walks it. */
function edgesOf(d: string): string[] {
  return lines(d).flatMap(({ points, isRing }) =>
    points.slice(0, isRing ? points.length : -1).flatMap((point, i) => {
      const [one, other] = [String(point), String(points[(i + 1) % points.length])];
      if (one === other) return [];
      return [one < other ? `${one}|${other}` : `${other}|${one}`];
    }),
  );
}

/** How many of `paths` have each edge. */
function owners(paths: readonly string[]): Map<string, number> {
  const count = new Map<string, number>();
  for (const d of paths) for (const edge of new Set(edgesOf(d))) count.set(edge, (count.get(edge) ?? 0) + 1);
  return count;
}

describe('simplify', () => {
  it('drops what lies within the tolerance of the line, and keeps what does not', () => {
    expect(simplify([[0, 0], [5, 0.4], [10, 0]], 1)).toEqual([[0, 0], [10, 0]]);
    expect(simplify([[0, 0], [5, 4], [10, 0]], 1)).toEqual([[0, 0], [5, 4], [10, 0]]);
  });

  it('keeps a ring, whose ends are one place, a ring', () => {
    const ring: [number, number][] = [[0, 0], [10, 0], [10, 10], [0, 10], [0, 0]];
    expect(simplify(ring, 1)).toEqual(ring);
  });
});

describe('drawMap', () => {
  // Two squares side by side with one border between them, which wobbles: arc 0, walked down by one and up by the other.
  const topology: Topology = {
    transform: { scale: [1, 1], translate: [0, 0] },
    arcs: [
      [[10, 10], [1, -3], [-1, -2], [1, -2], [-1, -3]],
      [[10, 0], [-10, 0], [0, 10], [10, 0]],
      [[10, 10], [10, 0], [0, -10], [-10, 0]],
    ],
    objects: {
      raions: {
        geometries: [
          { type: 'Polygon', id: 'UA5302', arcs: [[0, 1]] },
          { type: 'Polygon', id: 'UA6302', arcs: [[~0, 2]] },
        ],
      },
      capitals: { geometries: [{ coordinates: [5, 5], properties: { name: 'Полтава', side: 'right' } }] },
    },
  };

  it('simplifies a shared border once, so neighbours never part', () => {
    for (const tolerance of [0, 3, 40]) {
      const map = drawMap(topology, { width: 228, tolerance });
      const [left, right] = map.raions.map((raion) => new Set(walk(raion.d).flat().map(String)));
      const border = [...(left ?? [])].filter((point) => right?.has(point));
      // Its two ends, and every wobble both kept.
      expect(border.length).toBe(tolerance === 40 ? 2 : 5);
    }
  });

  it('puts north up, and fills the width', () => {
    const map = drawMap(topology, { width: 228, tolerance: 0 });
    expect([map.width, map.height]).toEqual([228, 128]);
    expect(map.cities).toEqual([{ name: 'Полтава', side: 'right', x: 64, y: 64 }]);
  });

  it('draws the border between two oblasts, and no outer one', () => {
    expect(walk(drawMap(topology, { width: 228, tolerance: 40 }).borders)).toEqual([[[114, 14], [114, 114]]]);
  });
});

describe('levelOf', () => {
  it('is the raion’s own, else its oblast’s, else none', () => {
    expect(levelOf('UA5308')).toBe('red');
    expect(levelOf('UA5302')).toBe('yellow');
    expect(levelOf('UA4602')).toBeNull();
  });
});

describe('the map of Ukraine', () => {
  const map = ukraineMap(loadTopology());
  // The raions as drawn, before their alerts gather them into areas, as the page draws them.
  const drawn = drawMap(loadTopology(), { width: 2400, tolerance: 2 });

  it('has all 139 raions, each in one area', () => {
    const rings = (d: string) => walk(d).length;
    expect(drawn.raions).toHaveLength(139);
    expect(rings(map.calm) + map.areas.reduce((sum, area) => sum + rings(area.d), 0)).toBeGreaterThanOrEqual(139);
  });

  it('keeps to its picture', () => {
    for (const d of [map.calm, map.borders, map.own, ...map.areas.map((area) => area.d)]) {
      for (const [x, y] of walk(d).flat()) {
        expect(x >= 0 && x <= map.width && y >= 0 && y <= map.height).toBe(true);
      }
    }
  });

  it('names the oblasts’ capitals, Simferopol and Sevastopol', () => {
    expect(map.cities).toHaveLength(26);
    expect(map.cities.map((city) => city.name)).toEqual(expect.arrayContaining(['Київ', 'Полтава', 'Сімферополь', 'Севастополь']));
  });

  it('has an alert of every kind, and lights them from the east', () => {
    expect(new Set(map.areas.map((area) => area.level))).toEqual(new Set(['red', 'yellow', 'day', 'part']));
    const wave = (code: string) => map.areas.find((area) => area.code === code)?.wave ?? Number.NaN;
    expect(wave('UA44')).toBeLessThan(wave('UA5308'));
    expect(wave('UA5308')).toBeLessThan(wave('UA7102'));
  });

  it('has no cracks: an edge of a raion is another raion’s too, but on the country’s border', () => {
    const count = [...owners(drawn.raions.map((raion) => raion.d)).values()];
    const [once, twice] = [1, 2].map((n) => count.filter((owned) => owned === n).length);
    expect(once / (once + twice)).toBeLessThan(0.25);
  });

  it('outlines Poltava oblast, the page’s, and nothing but its border', () => {
    const outline = edgesOf(map.own);
    expect(outline.length).toBeGreaterThan(50);
    const inside = owners(drawn.raions.filter((raion) => raion.id.startsWith('UA53')).map((raion) => raion.d));
    expect(outline.filter((edge) => inside.get(edge) !== 1)).toEqual([]);
  });

  it('is light enough to be a part of the page', () => {
    const drawn = [map.calm, map.borders, map.own, ...map.areas.map((area) => area.d)].join('');
    expect(gzipSync(drawn).length).toBeLessThan(30_000);
  });
});
