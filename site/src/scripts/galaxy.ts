// The galaxy of the app's first page, with the same sums and the same numbers (WelcomeGalaxy.swift in
// Packages/Shell/Sources/Onboarding). A spark falls out of the notch and bursts into it, two eyes open in its heart, and all
// of it winds slowly in to them. What Vortex holds, a timer, a file and so on, flies in with it: at the line around the eyes
// each thing bursts, and its dots take the places in the eyes that have become empty by then.
//
// A picture is a function of the time, of where the eyes look and of how glad they are. The galaxy minds nobody, only the
// eyes follow the pointer. Everything is in the app's points: `x` is counted from the notch's middle, `y` from the top edge.
//
// Only the hearts the eyes become are the page's own.

export interface Look {
  x: number;
  y: number;
}

export const galaxy = {
  /** How far down the picture reaches. */
  height: 340,
  /** The middle of the disc and of the eyes, and how far around it the line is. */
  middle: 170,
  line: 120,
  /** When the spark bursts. */
  burst: 0.55,
  /** A thing comes to the line every `gap` seconds, the first one at `first`; five are on their way at a time. */
  first: 4.3,
  gap: 4.4,
  /** So many seconds a dot goes along its arm from the line to its place in an eye, no faster than the stars. */
  inward: 5,
  /** The moment it stands still at, with everything in it: with Reduce Motion, and in the social preview (og/card.mjs). */
  still: 12,
} as const;

const TAU = Math.PI * 2;

// ---- Numbers

const clamp = (x: number) => (x < 0 ? 0 : x > 1 ? 1 : x);
const mix = (a: number, b: number, part: number) => a + (b - a) * part;
/** 0 at `a` and before it, 1 at `b` and after it, and a smooth way between. */
const smooth = (a: number, b: number, x: number) => {
  const part = clamp((x - a) / (b - a));
  return part * part * (3 - 2 * part);
};
/** From 0 to 1, slower and slower. */
const slowing = (x: number) => 1 - Math.pow(1 - clamp(x), 3);
/** From 0 to 1 and a little over it, as on a spring. */
const springing = (seconds: number) =>
  seconds <= 0 ? 0 : 1 - Math.exp(-2.304 * seconds) * (Math.cos(3.498 * seconds) + 0.6586 * Math.sin(3.498 * seconds));
const fraction = (x: number) => x - Math.floor(x);
/** The same number from 0 to 1 for the same `n` on every run. */
const chance = (n: number) => fraction(Math.sin(n * 127.1 + 3.7) * 43758.5453);
/** From -1 to 1, mostly near 0. */
const bell = (n: number) => (chance(n) + chance(n + 0.31) + chance(n + 0.67)) / 1.5 - 1;

/** Sines in a table, as fine as a tenth of a pixel at the galaxy's rim: thousands are asked for in every frame. */
const around = 16384;
const sines = Float32Array.from({ length: around }, (_, i) => Math.sin((i / around) * TAU));
const perRadian = around / TAU;
const quarter = around / 4;
const wrap = around - 1;
const sine = (angle: number) => sines[(angle * perRadian) & wrap]!;
const cosine = (angle: number) => sines[(angle * perRadian + quarter) & wrap]!;

/** How the notch gives as the spark leaves it, `seconds` ago. */
export const wobble = (seconds: number) => (seconds < 0 ? 0 : Math.exp(-7 * seconds) * Math.sin(22 * seconds));

// ---- What it is made of

/** Stars run in along their arm, or by themselves between the two, and begin anew at the rim. */
const starCount = 4800;
const firstStar = 1400;
const eyeCount = 1400;
/** Dots of one thing: as many as there are places in the eyes for them. */
const thingDots = 155;

type Line = [number, number][];

const ring = (x: number, y: number, radius: number): Line =>
  Array.from({ length: 65 }, (_, i) => [x + radius * Math.cos((i / 64) * TAU), y + radius * Math.sin((i / 64) * TAU)]);

/** The things, each in parts with their share of its dots: a timer, a file, the clipboard, a task and a key. */
const outlines: [share: number, lines: Line[]][][] = [
  [
    [0.74, [ring(0, 1.5, 8.8), [[-2.6, -11], [2.6, -11]], [[0, -11], [0, -7.4]]]],
    [0.26, [[[0, 1.5], [0, -4.2]]]],
  ],
  [[1, [[[-7, -10], [2, -10], [7, -5], [7, 10], [-7, 10], [-7, -10]], [[2, -10], [2, -5], [7, -5]]]]],
  [
    [0.76, [[[-4, -8], [-7.5, -8], [-7.5, 10], [7.5, 10], [7.5, -8], [4, -8]], [[-4, -10.4], [4, -10.4], [4, -6.2], [-4, -6.2], [-4, -10.4]]]],
    [0.24, [[[-3.8, -1.4], [3.8, -1.4]], [[-3.8, 2.4], [3.8, 2.4]], [[-3.8, 6.2], [1.2, 6.2]]]],
  ],
  [
    [0.68, [ring(0, 0, 9.6)]],
    [0.32, [[[-4.4, 0.4], [-1.2, 3.8], [4.8, -3.6]]]],
  ],
  [[1, [ring(-5.4, 0, 4.9), [[-0.4, 0], [10, 0], [10, 4.4]], [[5.4, 0], [5.4, 3.6]]]]],
];

/** Dots all along a drawing, a little off its lines: x, y, x, y… */
function dotsAlong(parts: (typeof outlines)[number]): Float32Array {
  const dots: number[] = [];
  parts.forEach(([share, lines], part) => {
    const pieces = lines.flatMap((line) => line.slice(1).map((to, i) => ({ from: line[i]!, to, length: Math.hypot(to[0] - line[i]![0], to[1] - line[i]![1]) })));
    const whole = pieces.reduce((sum, piece) => sum + piece.length, 0);
    const count = Math.round(thingDots * share);
    let piece = 0;
    let behind = 0;
    for (let index = 0; index < count; index++) {
      const at = ((index + 0.5) / count) * whole;
      while (piece < pieces.length - 1 && behind + pieces[piece]!.length < at) behind += pieces[piece++]!.length;
      const { from, to, length } = pieces[piece]!;
      const along = clamp((at - behind) / length);
      const own = index + 200 * part;
      dots.push(mix(from[0], to[0], along) + chance(own + 3) - 0.5, mix(from[1], to[1], along) + chance(own + 5) - 0.5);
    }
  });
  return Float32Array.from(dots);
}

/** Places in an open eye, each as far from those before it as the best of eight tries: along the lids, and from the upper
 *  one down to the lower one. */
function eyePlaces(count: number): { along: Float32Array; down: Float32Array } {
  const along = new Float32Array(count);
  const down = new Float32Array(count);
  const xs = new Float32Array(count);
  const ys = new Float32Array(count);
  const five = new Float64Array(5);
  for (let number = 0; number < count; number++) {
    let best = -1;
    for (let attempt = 1; attempt <= 8; attempt++) {
      const n = 8 * number + attempt;
      // The middle one of five numbers, as an eye is widest in its middle.
      for (let i = 0; i < 5; i++) five[i] = chance(n * 7.13 + (i + 1) * 31.7);
      const u = five.sort()[2]!;
      const v = chance(n * 3.77 + 5);
      const x = 5.016 * (6 * u * u - 4 * u * u * u - 1);
      const y = 27.8 * u * (1 - u) * (2 * v - 1);
      let room = Infinity;
      for (let other = 0; other < number; other++) {
        const dx = xs[other]! - x;
        const dy = ys[other]! - y;
        const far = dx * dx + dy * dy;
        if (far < room) room = far;
      }
      if (room <= best) continue;
      best = room;
      along[number] = u;
      down[number] = v;
      xs[number] = x;
      ys[number] = y;
    }
  }
  return { along, down };
}

/** Where the same dots stand in a heart, as close to each other as in the eye: x, y, x, y… from its middle. */
function heartPlaces({ along, down }: ReturnType<typeof eyePlaces>): Float32Array {
  // x = 16 sin³ t, y = 13 cos t - 5 cos 2t - 2 cos 3t - cos 4t: how high the heart's middle is at `x`, and how far from it
  // both its edges are.
  const at = (x: number) => {
    const t = Math.asin(Math.cbrt(Math.abs(x)));
    return { middle: 5 * Math.cos(2 * t) + Math.cos(4 * t) - 2.5, half: 13 * Math.cos(t) - 2 * Math.cos(3 * t) };
  };
  // As much of the heart is to the left of a dot as there was of the eye.
  const parts = 400;
  const toLeft = [0];
  for (let i = 0; i < parts; i++) toLeft.push(toLeft[i]! + at((2 * i + 1) / parts - 1).half);
  const places = new Float32Array(2 * along.length);
  along.forEach((u, i) => {
    const share = u * u * u * (6 * u * u - 15 * u + 10) * toLeft[parts]!;
    const part = toLeft.findIndex((left) => left >= share);
    const x = (2 * part - 1) / parts - 1;
    const { middle, half } = at(x);
    places[2 * i] = 6 * x;
    places[2 * i + 1] = 0.42 * (middle + half * (2 * down[i]! - 1));
  });
  return places;
}

// ---- How it moves

/** A point of the disc as one sees it, from a little above and leaning to the left. `project` leaves it here: hundreds of
 *  them in a frame, and none is kept. */
const spot = { x: 0.5, y: 0.5, depth: 0.5, scale: 1.5 };

function project(radius: number, angle: number, height = 0): void {
  const across = cosine(angle) * radius;
  const deep = sine(angle) * radius;
  spot.depth = deep * 0.921 - height * 0.39;
  spot.scale = 760 / (760 - spot.depth);
  const x = across * spot.scale;
  const y = (deep * 0.39 - height * 0.921) * spot.scale;
  spot.x = x * 0.9916 + y * 0.1296;
  spot.y = galaxy.middle - x * 0.1296 + y * 0.9916;
}

/** How far the galaxy has turned: fast at first. */
const turnAt = (time: number) => time * 0.17 + 3 * (1 - Math.exp((galaxy.burst - time) * 0.9));

const arrival = (thing: number) => galaxy.first + thing * galaxy.gap;

/** Which thing comes next. */
const nextAt = (time: number) => Math.max(0, Math.ceil((time - galaxy.first) / galaxy.gap));

/** Where on the line a thing arrives: on the near side, now on the left, now on the right. */
const landings = [0.787, -0.88, 0.905, -0.819, 1.173].map((angle) => Math.PI / 2 + angle);

/** Leaves in the spot where a thing is, and answers how much of its way is behind it. Its places and turns were searched
 *  for: no two things come near each other, nor any of them the eyes. */
function placeThing(thing: number, time: number): number {
  const gone = 1 - (arrival(thing) - time) / (5 * galaxy.gap);
  const way = clamp(gone);
  const angle = landings[thing % 5]! - 2.706 * (1 - way) - 0.729 * (1 - way * way * way);
  project(galaxy.line + 126 * (1 - Math.pow(way, 1.7)), angle, -14.6 * Math.sin(angle));
  return gone;
}

/** Where the eyes look while nobody moves the pointer. They see each thing off its last two seconds, look ahead once they
 *  have it, and glance up at those that are far yet. */
export function idleLook(time: number): Look {
  const next = nextAt(time);
  const last = next - 1;
  const since = time - arrival(last);
  const toward = (thing: number): Look => {
    placeThing(thing, time);
    return { x: clamp(spot.x / 210 + 0.5) * 2 - 1, y: clamp((spot.y - galaxy.middle) / 150 + 0.5) * 2 - 1 };
  };
  if (last >= 0 && since < 0.4) return toward(last);
  if (time > 2.7 && since > galaxy.gap - 2.1) return toward(next);
  return last >= 0 && since > 1.5 ? { x: last % 2 === 0 ? -0.6 : 0.6, y: -0.4 } : { x: 0, y: 0 };
}

/** Where the eyes look to see a pointer at `x`, `y`. */
export function lookAt(x: number, y: number): Look {
  const down = y - galaxy.middle;
  const far = Math.max(Math.hypot(x, down), 150);
  return { x: x / far, y: down / far };
}

const blink = (since: number) => (since < 0 ? 0 : since < 0.06 ? since / 0.06 : since < 0.11 ? 1 : 1 - clamp((since - 0.11) / 0.15));

/** So long after a thing has burst its `number`th dot is in its place. */
const landsAfter = (number: number) => 2.4 + 1.3 * chance(number + 19);

// ---- The picture

/** Of a star that has so much of its way left, in fine steps: how far from the middle it is, how far back along its arm, and
 *  how bright. What takes a power and a logarithm is looked up, thousands of times a frame. */
const steps = 8192;
const radiusOf = new Float32Array(steps);
const backOf = new Float32Array(steps);
const fadeOf = new Float32Array(steps);
for (let i = 0; i < steps; i++) {
  const left = (i + 0.5) / steps;
  radiusOf[i] = 74 + 184 * Math.pow(left, 1.1);
  backOf[i] = Math.log(radiusOf[i]! / 74) * 2.5;
  fadeOf[i] = smooth(1, 0.9, left) * mix(0.12, 1, smooth(0, 0.16, left));
}

/** Below so much light nobody sees a dot. */
const faint = 0.05;
/** The most dots a picture has: the stars, the eyes and what is on its way to them, the things, and the lines. */
export const mostDots = starCount + 2 * eyeCount + 5 * (thingDots + 5) + 3600;

export class Galaxy {
  // The stars.
  private readonly stars: number;
  private readonly late: Float32Array;
  private readonly light: Float32Array;
  private readonly size: Float32Array;
  private readonly way: Float32Array;
  private readonly aside: Float32Array;
  private readonly height: Float32Array;

  // The dots of the eyes, and what of their places in them never changes.
  private readonly eyeCubic = new Float32Array(eyeCount);
  private readonly eyeSoft = new Float32Array(eyeCount);
  private readonly eyeBend = new Float32Array(eyeCount);
  private readonly eyeDown = new Float32Array(eyeCount);
  private readonly eyeThick = new Float32Array(eyeCount);
  private readonly eyeLate = new Float32Array(eyeCount);
  private readonly eyeLight = new Float32Array(eyeCount);
  private readonly eyeAside = new Float32Array(eyeCount);
  private readonly eyeLife = new Float32Array(eyeCount);
  private readonly hearts: Float32Array;

  private readonly things = outlines.map(dotsAlong);

  /** The dots of the last picture, as `DotCanvas` draws them. All are white, so it doesn't matter which one is drawn first. */
  readonly dots = new Float32Array(mostDots * 4);
  private count = 0;
  private readonly shades = new Float64Array(4 * 6);

  /** `share`: how many of the app's stars there are, for a smaller picture. */
  constructor(share = 1) {
    const stars = (this.stars = Math.round(starCount * share));
    const own = (of: (i: number) => number) => Float32Array.from({ length: stars }, (_, index) => of(firstStar + index));
    this.late = own((i) => chance(i + 97));
    this.light = own((i) => 0.28 + 0.72 * chance(i + 53));
    this.size = own((i) => 0.5 + 0.55 * Math.pow(chance(i + 31), 2));
    this.way = own((i) => Math.pow(chance(i + 11), 0.9));
    this.aside = own((i) => bell(i + 7));
    this.height = own((i) => bell(i + 501));

    const places = eyePlaces(eyeCount / 2);
    this.hearts = heartPlaces(places);
    for (let i = 0; i < eyeCount; i++) {
      const u = places.along[i >> 1]!;
      const rest = 1 - u;
      const bend = 3 * u * rest;
      this.eyeCubic[i] = u * u * u - rest * rest * rest;
      this.eyeSoft[i] = bend * (u - rest);
      this.eyeBend[i] = bend;
      this.eyeDown[i] = places.down[i >> 1]!;
      this.eyeThick[i] = chance(i + 29) - 0.5;
      this.eyeLate[i] = chance(i + 97);
      this.eyeLight[i] = 0.28 + 0.72 * chance(i + 53);
      this.eyeAside[i] = bell(i + 7);
      this.eyeLife[i] = 16 + 12 * chance(i + 211);
    }
  }

  /**
   * Puts the picture at `time` into `dots`, in the app's points around the notch's middle, and answers how many there are.
   * `look`: from -1 to 1, to the right and down. `glad`: from 0 to 1, how much the eyes smile. `half`: how much room there is
   * on each side. `notch`: how far down the notch reaches. `love`: from 0 to 1, how much the eyes are hearts.
   */
  picture(time: number, look: Look, glad: number, half: number, notch: number, love = 0): number {
    this.count = 0;
    const age = time - galaxy.burst;
    if (age <= 0) {
      this.addSpark(time, notch - 8);
      return this.count;
    }
    const next = nextAt(time);
    const last = next - 1;
    const since = last >= 0 ? time - arrival(last) : Infinity;
    this.addStars(time, age, next, since, half);
    this.addLine(time, last, since);
    this.addThings(time, next);
    this.addEyes(time, age, next, since, look, glad, love);
    // A ring goes out from the spark as it bursts, and a small one from each thing.
    if (age < 0.7) this.addRing(0, galaxy.middle, 330 * slowing(age / 0.7), 0.39, 0.7 * Math.pow(1 - age / 0.7, 2));
    if (since < 0.55) {
      placeThing(last, arrival(last));
      this.addRing(spot.x, spot.y, 6 + 38 * slowing(since / 0.55), 0.7, 0.9 * Math.pow(1 - since / 0.55, 2));
    }
    return this.count;
  }

  private dot(x: number, y: number, size: number, light: number): void {
    if (light < faint || this.count >= mostDots) return;
    const at = 4 * this.count++;
    this.dots[at] = x;
    this.dots[at + 1] = y;
    this.dots[at + 2] = size;
    this.dots[at + 3] = light > 1 ? 1 : light;
  }

  /** A line is a row of round dots, each half over the one before it. */
  private line(x0: number, y0: number, x1: number, y1: number, width: number, light: number): void {
    if (light < 0.02) return;
    const count = Math.max(1, Math.ceil((2 * Math.hypot(x1 - x0, y1 - y0)) / width));
    const each = 1 - Math.sqrt(1 - Math.min(1, light));
    for (let i = 0; i < count && this.count < mostDots; i++) {
      const at = 4 * this.count++;
      this.dots[at] = mix(x0, x1, i / count);
      this.dots[at + 1] = mix(y0, y1, i / count);
      this.dots[at + 2] = -width / 2;
      this.dots[at + 3] = each;
    }
  }

  // ---- The galaxy

  /** How much of the things is there: they gather out of dots. */
  private static born(time: number): number {
    return smooth(1.6, 2.5, time);
  }

  private addStars(time: number, age: number, next: number, since: number, half: number): void {
    // They keep off a thing, so that one can read it: where it is, how big, and how much of it is there.
    const born = Galaxy.born(time);
    const { shades } = this;
    let shadeCount = 0;
    const shade = (there: number) => {
      if (there <= 0) return;
      shades.set([spot.x, spot.y, 1 / spot.scale, 0.88 * there], 4 * shadeCount++);
    };
    for (let thing = next; thing < next + 5; thing++) shade(smooth(0, 0.09, placeThing(thing, time)) * born);
    if (since < 0.5) {
      placeThing(next - 1, arrival(next - 1));
      shade((1 - smooth(0, 0.5, since)) * born);
    }

    const turn = turnAt(time);
    const flash = 0.5 * Math.exp(-3.4 * age);
    const spring = springing(age);
    const run = Math.max(0, age - 0.8);
    const armRun = run / 18;
    const lonerRun = run / 25;
    // The burst is over once every star has got to its place.
    const settled = age > 6;
    const { late: lates, light: lights, size: sizes, way: ways, aside: asides, height: heights, dots, stars } = this;
    let at = 4 * this.count;
    for (let i = 0; i < stars; i++) {
      const index = firstStar + i;
      const isLoner = index % 5 === 0;
      const late = lates[i]!;
      let left = ways[i]! - (isLoner ? lonerRun : armRun);
      left -= Math.floor(left);
      const step = (left * steps) | 0;
      const out = settled ? 1 : mix(slowing(age / (0.9 + 0.7 * late)), spring, 0.35);
      const radius = (isLoner ? 84 + 184 * left : radiusOf[step]!) * out;
      const angle = isLoner
        ? late * TAU + 1.4 * (1 - left) + turn * 0.8
        : (index & 1) * Math.PI - backOf[step]! + asides[i]! * (0.62 - 0.3 * left) + turn;
      const height = heights[i]! * (15 - 11 * left) * out;

      // As `project` has it, but for thousands: nothing leaves this loop but the dot.
      const around = angle * perRadian;
      const across = sines[(around + quarter) & wrap]! * radius;
      const deep = sines[around & wrap]! * radius;
      const depth = deep * 0.921 - height * 0.39;
      const scale = 760 / (760 - depth);
      const flatX = across * scale;
      const flatY = (deep * 0.39 - height * 0.921) * scale;
      const x = flatX * 0.9916 + flatY * 0.1296;
      const y = galaxy.middle - flatX * 0.1296 + flatY * 0.9916;

      let near = 0.5 + depth / 420;
      near = near < 0 ? 0 : near > 1 ? 1 : near;
      const shine = 0.82 + 0.18 * sines[((time * (1.5 + 3 * late) + late * 40) * perRadian) & wrap]!;
      let light = lights[i]! * shine * (0.34 + 0.66 * near) * fadeOf[step]!;
      light = (isLoner ? light * 0.55 : light) + flash;
      if (light < faint) continue;
      for (let k = 0; k < 4 * shadeCount; k += 4) {
        const dx = (x - shades[k]!) * shades[k + 2]!;
        if (dx > 30 || dx < -30) continue;
        const dy = (y - shades[k + 1]!) * shades[k + 2]!;
        const far = dx * dx + dy * dy;
        if (far < 900) light *= 1 - shades[k + 3]! * smooth(30, 17, Math.sqrt(far));
      }
      // By the screen's sides they fade, so those never cut the galaxy.
      const room = half - (x < 0 ? -x : x);
      if (room < 34) light *= smooth(2, 34, room);
      if (light < faint) continue;
      dots[at] = x;
      dots[at + 1] = y;
      dots[at + 2] = sizes[i]! * (0.62 + 0.63 * near) * scale * (isLoner ? 0.9 : 1);
      dots[at + 3] = light > 1 ? 1 : light;
      at += 4;
    }
    this.count = at / 4;
  }

  /** The line, and the light that runs round it from where a thing has burst. */
  private addLine(time: number, last: number, since: number): void {
    const there = smooth(2.2, 3.2, time);
    if (there <= 0) return;
    project(galaxy.line, 0);
    let x = spot.x;
    let y = spot.y;
    for (let part = 1; part <= 72; part++) {
      const angle = (part / 72) * TAU;
      project(galaxy.line, angle);
      let light = 0.135 + 0.065 * Math.sin(angle);
      if (since < 2.2) {
        const far = Math.abs(((angle - landings[last % 5]! + 3 * Math.PI) % TAU) - Math.PI);
        light += 0.9 * (Math.exp(-5 * Math.pow(far - since * 2.1, 2)) * (1 - since / 2.2) + Math.exp(-9 * far * far - 4 * since));
      }
      this.line(x, y, spot.x, spot.y, 1.1, light * there);
      x = spot.x;
      y = spot.y;
    }
  }

  private addThings(time: number, next: number): void {
    const born = Galaxy.born(time);
    for (let thing = next; thing < next + 5; thing++) {
      const gone = placeThing(thing, time);
      const there = smooth(0, 0.09, gone) * born;
      if (there <= 0.01) continue;
      // The nearer it comes, the brighter it is.
      const light = there * mix(0.5, 1, clamp(0.5 + spot.depth / 420)) * mix(0.85, 1, smooth(0.7, 1, gone));
      const size = mix(1.42, 1.62, smooth(0.6, 1, gone)) * spot.scale;
      const apart = 34 * (1 - there);
      const dots = this.things[thing % 5]!;
      for (let i = 0; i < dots.length; i += 2) {
        const angle = (i / 2) * 2.4;
        this.dot(spot.x + dots[i]! * size + Math.cos(angle) * apart, spot.y + dots[i + 1]! * size + Math.sin(angle) * apart, 0.84, light);
      }
    }
  }

  // ---- The eyes

  private addEyes(time: number, age: number, next: number, since: number, look: Look, glad: number, love: number): void {
    const last = next - 1;
    // They light up as the dots of a thing reach them, wince as it bursts, and blink as they turn to the next one.
    const power = last >= 0 ? smooth(2.4, 3.4, since) * (1 - smooth(3.5, 4.4, since)) : 0;
    const shut = Math.max(blink(since - 0.03), blink(since - 2.28), glad);
    const stretch = 1 + 0.035 * power;

    // Between two lids, curved as the app's character has them. Shut, an eye is a line.
    const half = 3.8 + 0.8 * shut;
    const soft = half * (1 - 0.5 * shut);
    const line = 2.4 - 6.9 * glad;
    const upper = shut * (line + 8.2) - 8.2;
    const lower = shut * (line - 8.2) + 8.2;
    const apart = 6.4 + 0.7 * Math.max(shut, love) - 0.4 * Math.abs(look.x);
    const beat = 1 + 0.08 * Math.pow(Math.max(0, Math.sin(5.6 * time)), 4);

    const hungry = next === 0 ? 2.9 : arrival(last) + 1.6;
    const fed = arrival(next) - 0.5;
    const turn = turnAt(time);
    let hitX = 0;
    let hitY = 0;
    let hitScale = 1;
    if (last >= 0) {
      placeThing(last, arrival(last));
      hitX = spot.x;
      hitY = spot.y;
      hitScale = spot.scale;
    }

    for (let i = 0; i < eyeCount; i++) {
      const late = this.eyeLate[i]!;
      const bend = this.eyeBend[i]!;
      const side = i % 2 === 0 ? -1 : 1;
      // The eye at the side they look to is farther away.
      const far = Math.max(0, look.x * side);
      const inX = (half * this.eyeCubic[i]! + soft * this.eyeSoft[i]!) * 1.32 * (1 - 0.16 * far);
      const inY = (bend * mix(upper, lower, this.eyeDown[i]!) * 1.13 + this.eyeThick[i]! * 3 * shut) * (1 - 0.05 * far);
      // Into the heart one dot goes after another.
      const heart = 2 * (i >> 1);
      const part = smooth(0.4 * late, 0.6 + 0.4 * late, love);
      const x = (side * apart + mix(inX, this.hearts[heart]! * beat, part) + look.x * 2.8) * 4.6;
      const y = galaxy.middle + (mix(inY, this.hearts[heart + 1]! * beat, part) + look.y * 2.3) * 4.6 * stretch;

      // Before a thing comes its places become empty, one after another, and wait for its dots: each thing fills every
      // ninth, not those of the one before it.
      const number = Math.floor(i / 9);
      if (last >= 0 && i % 9 === (2 * last) % 9 && since < landsAfter(number)) {
        this.addBurst(number, since, last, hitX, hitY, hitScale, x, y);
        continue;
      }
      if (i % 9 === (2 * next) % 9) {
        const went = time - mix(hungry, fed, late);
        if (went > 0) {
          this.addLeaving(x, y, went);
          continue;
        }
      }
      const gathered = smooth(1.35 + late * 0.5, 2.1 + late * 0.5, time);
      if (gathered < 1) {
        this.addGathering(time, age, late, this.eyeLight[i]!, x, y, gathered);
        continue;
      }
      this.dot(x, y, 1 + 0.1 * power, 0.62 + 0.38 * this.eyeLight[i]! + 0.3 * power);

      // In the others a new dot is there before the old one goes: it comes along the arm.
      if (time <= 2.9) continue;
      const life = this.eyeLife[i]!;
      const old = fraction(time / life + late) * life;
      const gone = 1 - (life - old) / galaxy.inward;
      if (gone > 0) {
        const radius = galaxy.line * mix(1, 0.38, gone);
        project(radius, (i % 2) * Math.PI - Math.log(radius / 74) * 2.5 + 0.55 * this.eyeAside[i]! + turn);
        const near = smooth(0.3, 1, gone);
        this.dot(mix(spot.x, x, near), mix(spot.y, y, near), 0.85, smooth(0, 0.2, gone) * mix(0.35, 0.95, gone) * smooth(2.9, 4.6, time));
      } else if (time - old > 3.2) {
        this.addLeaving(x, y, old);
      }
    }
  }

  /** A dot that has done its time: the whirl takes it along, and it fades. */
  private addLeaving(x: number, y: number, seconds: number): void {
    const gone = seconds / 1.4;
    if (gone >= 1) return;
    const angle = 0.5 * gone;
    const far = 1 + 0.42 * gone;
    const up = y - galaxy.middle;
    this.dot(
      (x * Math.cos(angle) - up * Math.sin(angle)) * far,
      galaxy.middle + (x * Math.sin(angle) + up * Math.cos(angle)) * far * mix(1, 0.8, gone),
      mix(1, 0.5, gone),
      0.7 * (1 - gone),
    );
  }

  /** At first the dots swarm in the heart of the galaxy: `gathered` of the way to its place this one has come. */
  private addGathering(time: number, age: number, late: number, light: number, x: number, y: number, gathered: number): void {
    const angle = 3 * (1 - gathered);
    const up = y - galaxy.middle;
    const own = late * 50 + time;
    const swarm = (70 * slowing(age / 1.2) + 30 * late) * (1 - gathered);
    this.dot(
      x * Math.cos(angle) - up * Math.sin(angle) + Math.cos(own) * swarm,
      galaxy.middle + (x * Math.sin(angle) + up * Math.cos(angle)) * mix(0.5, 1, gathered) + Math.sin(own) * swarm * 0.45,
      mix(0.7, 1, gathered),
      mix(light * 0.7, 0.62 + 0.38 * light, gathered),
    );
  }

  /** A dot of the thing that has burst: it flies off, hangs there for a moment, and the whirl carries it along into the eye. */
  private addBurst(number: number, since: number, last: number, hitX: number, hitY: number, scale: number, x: number, y: number): void {
    const drawing = this.things[last % 5]!;
    const at = (number % (drawing.length / 2)) * 2;
    const fromX = drawing[at]!;
    const fromY = drawing[at + 1]!;
    const own = chance(number + 71);
    const apart = slowing(since / 0.65);
    const angle = Math.atan2(fromY, fromX) + 1.5 * (own - 0.5);
    const far = (16 + 46 * chance(number + 133)) * apart;
    const way = smooth(0.3 + 0.3 * own, landsAfter(number), since);
    const turn = Math.sin(Math.PI * way) * (0.15 + 0.2 * own);
    const size = 1.62 * scale;
    const px = mix(hitX + fromX * size + Math.cos(angle) * far, x, way);
    const py = (mix(hitY + fromY * size + Math.sin(angle) * far * 0.72, y, way) - galaxy.middle) / 0.55;
    this.dot(
      px * Math.cos(turn) - py * Math.sin(turn),
      galaxy.middle + (px * Math.sin(turn) + py * Math.cos(turn)) * 0.55,
      mix(1.45 - 0.3 * apart, 1, way),
      0.78 + 0.22 * own + 0.4 * (1 - apart),
    );
  }

  // ---- The spark, and the rings

  /** It falls from `top`, inside the notch. */
  private addSpark(time: number, top: number): void {
    const part = clamp(time / galaxy.burst);
    const y = mix(top, galaxy.middle, part * part);
    const pieces = 12;
    for (let i = 0; i < pieces; i++) {
      this.line(0, y - 60 * part * (1 - i / pieces), 0, y - 60 * part * (1 - (i + 1) / pieces), 1.6, (0.8 * (i + 0.5)) / pieces);
    }
    this.dot(0, y, -(1.6 + 1.4 * part), 1);
  }

  private addRing(x: number, y: number, radius: number, flat: number, light: number): void {
    const parts = 96;
    const lean = -0.13;
    const at = (part: number): [number, number] => {
      const across = Math.cos((part / parts) * TAU) * radius;
      const down = Math.sin((part / parts) * TAU) * radius * flat;
      return [x + across * Math.cos(lean) - down * Math.sin(lean), y + across * Math.sin(lean) + down * Math.cos(lean)];
    };
    for (let part = 0; part < parts; part++) this.line(...at(part), ...at(part + 1), 1.2, light);
  }
}
