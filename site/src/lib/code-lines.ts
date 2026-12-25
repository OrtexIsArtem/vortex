// Claude at work, drawn on Claude Code's page: lines of code as one sees them from afar, in columns as wide as a step of the
// work, one after another. While it waits nothing is written. Always the same for the same `seed`, so the server and the
// browser draw one picture. Pure: components/agents/ and scripts/agents/tape.ts put it on the page.

export interface CodeLines {
  /** Paths for a round pen, from the brightest to the dimmest: what a glance catches, the rest, and the punctuation. */
  bright: string;
  plain: string;
  dim: string;
}

/** A column's width, in units: a step of the work. */
const column = { least: 84, most: 150, gap: 20 };
/** How far a line is in, how long its words are, and what is between them. */
const indent = 11;
const word = { least: 8, most: 36, gap: 7 };

/** Work that stops after `long` of its `width` units ends there, or where its last column did, if a new one has only just
 * begun: two units of that look like a post, not like code. */
export function endOfWork(seed: number, width: number, long: number): number {
  const begun = columnsOf(width, betweenFrom(randomFrom(seed))).findLast(({ left }) => left < long);
  return begun && begun.left > 0 && long - begun.left < column.gap ? begun.left - column.gap : long;
}

/** `width` units of work, `rows` lines high, a line a unit of height: a line's middle is at a half. */
export function codeLines(seed: number, width: number, rows: number): CodeLines {
  const random = randomFrom(seed);
  const between = betweenFrom(random);
  const lines: CodeLines = { bright: '', plain: '', dim: '' };
  for (const { left, right } of columnsOf(width, between)) {
    let depth = 0;
    for (let row = 0; row < rows; row++) {
      // Blocks open and close: a line goes in by one step, stays, or comes out again. Now and then one is empty.
      if (row > 0 && random() < 0.07) continue;
      const way = random();
      depth = row === 0 ? 0 : Math.max(0, Math.min(3, depth + (way < 0.34 ? 1 : way > 0.72 ? -1 : 0)));
      let x = left + depth * indent;
      // Short lines and long ones, and the first word is the brightest.
      const end = Math.min(right, x + between(0.42, 1.3) * (right - x));
      for (let index = 0; x + word.least <= end || index === 0; index++) {
        const long = Math.min(between(word.least, word.most), Math.max(right - x, 3));
        const light = random();
        const pen = index === 0 ? (light < 0.62 ? 'bright' : 'plain') : light < 0.2 ? 'bright' : light < 0.64 ? 'plain' : 'dim';
        lines[pen] += `M${round(x)} ${row + 0.5}h${round(long)}`;
        x += long + word.gap;
      }
    }
  }
  return lines;
}

/** Where the columns stand in `width`: the last one ends with it. */
function columnsOf(width: number, between: (least: number, most: number) => number): { left: number; right: number }[] {
  const columns: { left: number; right: number }[] = [];
  let left = 0;
  while (left < width) {
    const right = left + between(column.least, column.most);
    // What would be left over is too narrow for a column of its own.
    const isLast = right + column.gap + column.least * 0.8 > width;
    columns.push({ left, right: isLast ? width : right });
    if (isLast) break;
    left = right + column.gap;
  }
  return columns;
}

const betweenFrom = (random: () => number) => (least: number, most: number) => least + random() * (most - least);

/** Numbers from 0 to 1 that look random, the same ones for the same seed. */
function randomFrom(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return state / 4294967296;
  };
}

const round = (n: number) => +n.toFixed(1);
