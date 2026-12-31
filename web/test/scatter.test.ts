/**
 * Holds the surfaces that never repeat to `scatter.json`, as the Kotlin and the
 * Swift are held to it. Written again with `SCATTER_FIXTURE_WRITE=1 npm test`.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { type Area, blows, SHEETS } from '../src/core/scatter';
import { drawTile } from '../src/core/surface';

type Kind = keyof typeof SHEETS;
interface Golden {
  places: { kind: Kind; area: Area; rows: { y: number; values: number[][] }[] }[];
}

const FILE = new URL('./scatter.json', import.meta.url);
const KINDS = Object.keys(SHEETS) as Kind[];
/** One over the middle of the screen, one far up and left of it, and one far down and right. */
const AREAS: Area[] = [
  { left: -40, top: -30, w: 80, h: 60, scale: 1 },
  { left: -5210, top: -7033, w: 60, h: 90, scale: 2.625 },
  { left: 3307, top: 2411, w: 70, h: 80, scale: 1.7 },
];

/** A row's heights, sheens and, when it has one, its aim across and down. */
const columns = (kind: Kind, area: Area, y: number): number[][] => {
  const { height, sheen, aim } = SHEETS[kind](area)(y);
  return [height, sheen, ...(aim ? [aim.x, aim.y] : [])].map((row) => Array.from(row));
};

if (process.env.SCATTER_FIXTURE_WRITE) {
  const places = KINDS.flatMap((kind) =>
    AREAS.map((area) => ({
      kind,
      area,
      rows: [0, 19, 37, 58].map((down) => ({
        y: area.top + down,
        values: columns(kind, area, area.top + down).map((row) =>
          row.map((v) => Number(v.toFixed(7))),
        ),
      })),
    })),
  );
  writeFileSync(FILE, `${JSON.stringify({ places })}\n`);
}

const furthest = (a: number[][], b: number[][]): number =>
  Math.max(...a.flatMap((row, k) => row.map((v, i) => Math.abs(v - b[k][i]))));

test('draws what the fixture has', () => {
  const { places }: Golden = JSON.parse(readFileSync(FILE, 'utf8'));
  expect(places.length).toBe(KINDS.length * AREAS.length);
  for (const { kind, area, rows } of places) {
    for (const { y, values } of rows) {
      expect(furthest(columns(kind, area, y), values), `${kind} ${y}`).toBeLessThan(1e-6);
    }
  }
});

test.each(KINDS)('%s is the same at a place whatever area it is drawn in', (kind) => {
  const whole: Area = { left: -400, top: -300, w: 800, h: 600, scale: 1.5 };
  const part: Area = { left: 93, top: -61, w: 50, h: 40, scale: 1.5 };
  for (let y = part.top; y < part.top + part.h; y += 3) {
    const from = part.left - whole.left;
    const cut = columns(kind, whole, y).map((row) => row.slice(from, from + part.w));
    expect(furthest(columns(kind, part, y), cut)).toBeLessThan(1e-9);
  }
});

test('no two blows are nearer than the least, across cells too', () => {
  const all = blows({ left: -500, top: -500, w: 1000, h: 1000, scale: 1 });
  let least = Number.POSITIVE_INFINITY;
  all.forEach((a, i) => {
    for (const b of all.slice(i + 1)) least = Math.min(least, Math.hypot(a.x - b.x, a.y - b.y));
  });
  expect(all.length).toBeGreaterThan(1000);
  expect(least).toBeGreaterThan(19.5);
});

test.each(KINDS)('%s drawn in bands is the whole', (kind) => {
  for (const scale of [1.5, 2.625]) {
    const shape = { kind, w: 61, h: 83, scale };
    const bands = [0, 20, 41, 83].flatMap((from, i, all) =>
      i < 3 ? [...drawTile(shape, from, all[i + 1]).values] : [],
    );
    expect(bands).toEqual([...drawTile(shape).values]);
  }
});
