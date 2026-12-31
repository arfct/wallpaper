/** Holds the port to `golden.json`, which Android's `WallpaperFixtureTest` writes from the code this was ported from. */
import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { bottom, darker, hsv, type Oklch, okhsv, render, type Spec, top } from '../src/core/color';
import { read, write } from '../src/core/line';
import { KIND_KEYS, KINDS, tile } from '../src/core/texture';
import { applyWash } from '../src/core/wash';

interface Golden {
  width: number;
  height: number;
  seed: number;
  pictures: { line: string; unit?: number; rgba: string }[];
  field: {
    hue: number;
    s: number;
    v: number;
    color: number[];
    darker: number[];
    around: number[];
  }[];
}

const golden: Golden = JSON.parse(
  readFileSync(
    new URL('../../android/wallpaper-core/src/test/resources/golden.json', import.meta.url),
    'utf8',
  ),
);

/** The fixture's photo: red across, green down, blue a pattern of both. */
function photo(w: number, h: number) {
  const px = new Uint8ClampedArray(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const x = i % w;
    const y = Math.floor(i / w);
    px.set(
      [
        Math.floor((x * 255) / (w - 1)),
        Math.floor((y * 255) / (h - 1)),
        (x * 37 + y * 53) % 256,
        255,
      ],
      i * 4,
    );
  }
  return px;
}

test('the fixture has every picture', () => {
  expect(golden.pictures).toHaveLength(46);
});

test.each(golden.pictures)('draws what Android draws: $line', ({ line, unit, rgba }) => {
  const { width: w, height: h, seed } = golden;
  const spec = read(line) as Spec;
  const drawn = spec.wash
    ? applyWash(photo(w, h), w, h, spec, seed)
    : render(spec, w, h, seed, unit);
  const kept = Buffer.from(rgba, 'base64');
  expect(drawn).toHaveLength(kept.length);
  // One step: the last bit of a platform's cos or pow can round a channel the other way.
  expect(Math.max(...drawn.map((v, i) => Math.abs(v - kept[i])))).toBeLessThanOrEqual(1);
});

const parts = ({ l, c, h }: Oklch) => [l, c, h];

test.each(golden.field)('the field and shades match Android at $hue $s $v', (place) => {
  const color = okhsv(place.hue, place.s, place.v);
  const auto: Spec = { first: color, gradient: true, bias: 0.5 };
  const mine = [color, darker(color, 0.2), top(auto), bottom(auto)].flatMap(parts);
  const kept = [...place.color, ...place.darker, ...place.around];
  mine.forEach((v, i) => {
    expect(Math.abs(v - kept[i])).toBeLessThan(1e-6);
  });
  const back = hsv(color, place.hue);
  expect(Math.abs(back.s - place.s)).toBeLessThan(1e-3);
  expect(Math.abs(back.v - place.v)).toBeLessThan(1e-3);
});

test('a line is kept as Android keeps it', () => {
  for (const { line } of golden.pictures) expect(write(read(line) as Spec)).toBe(line);
});

test.each([
  '',
  'plaid 0.5 0.1 250',
  'solid 0.5 0.1',
  'solid 0.5 x 250',
  'solid 0.5 0.1 250 wash sepia 0.5',
  'gradient 0.5 0.1 250 0.2 0.1 250 mid 0.4 0.1',
  'solid 0.5 0.1 250 texture linen',
  'solid 0.5 0.1 250 texture linen 0.5 x',
])('is not a line: "%s"', (line) => {
  expect(read(line)).toBeUndefined();
});

test('an unknown texture keeps its colors', () => {
  const line = 'gradient 0.70000 0.15000 60.000';
  expect(read(`${line} texture tweed 0.500 1.000`)).toEqual(read(line));
});

test.each(KIND_KEYS)('a larger %s is the same shapes', (kind) => {
  const { across, down } = KINDS[kind];
  const h = Math.round((240 * down) / across);
  const small = tile({ kind, w: 240, h, scale: 240 / across });
  const large = tile({ kind, w: 480, h: 2 * h, scale: 480 / across });
  expect([large.w, large.h]).toEqual([small.w * 2, small.h * 2]);
  let off = 0;
  for (let y = 0; y < small.h; y++) {
    for (let x = 0; x < small.w; x++) {
      for (let k = 0; k < 3; k++) {
        const at = (dx: number, dy: number) =>
          large.values[((2 * y + dy) * large.w + 2 * x + dx) * 3 + k];
        const mean = (at(0, 0) + at(1, 0) + at(0, 1) + at(1, 1)) / 4;
        off += Math.abs(mean - small.values[(y * small.w + x) * 3 + k]);
      }
    }
  }
  expect(off / small.values.length).toBeLessThan(0.05);
});
