/**
 * Holds the curve and the lightboxes to `curve.json`, as the Swift is held to it.
 * Written again with `CURVE_FIXTURE_WRITE=1 npm test`.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { render, type Spec } from '../src/core/color';
import { AXES, lay, needs } from '../src/core/curve';
import { read } from '../src/core/line';
import { shine } from '../src/core/texture';
import { applyWash } from '../src/core/wash';

interface Golden {
  width: number;
  height: number;
  unit: number;
  seed: number;
  pictures: { line: string; rgba: string }[];
}

const FILE = new URL('./curve.json', import.meta.url);
const [W, H, UNIT, SEED] = [24, 32, 0.5, 7];
const COLORS = 'gradient 0.85000 0.12000 80.000 0.40000 0.14000 300.000';
const BENDS = AXES.flatMap((axis) => [`curve ${axis} 0.700`, `curve ${axis} -0.600`]);
const LINES = [
  ...BENDS.map((bend) => `${COLORS} ${bend}`),
  ...BENDS.map((bend) => `${COLORS} texture seeded 0.800 1.000 ${bend} reflect 0.600`),
  `${COLORS} texture damask 0.700 0.800 reflect 0.200`,
  `${COLORS} mid 0.60000 0.18000 20.000 0.400 texture hammered 1.000 1.000 reflect 0.900`,
  `solid 0.50000 0.10000 200.000 texture reeded 0.600 1.000 curve horizontal 1.000 reflect 0.800`,
  ...BENDS.map((bend) => `${COLORS} ${bend} wash duotone 0.800`),
];

/** Red across, green down, blue a pattern of both, at the size the curve needs. */
function photo(spec: Spec) {
  const [w, h] = needs(spec.curve, W, H);
  const px = new Uint8ClampedArray(w * h * 4);
  for (let y = 0, p = 0; y < h; y++)
    for (let x = 0; x < w; x++, p += 4)
      px.set(
        [
          Math.trunc((x * 255) / (w - 1)),
          Math.trunc((y * 255) / (h - 1)),
          (x * 7 + y * 5) % 256,
          255,
        ],
        p,
      );
  return px;
}

function draw(line: string): Uint8ClampedArray {
  const spec = read(line) as Spec;
  if (!spec.wash) return render(spec, W, H, SEED, UNIT);
  const px = applyWash(lay(photo(spec), spec.curve, W, H), W, H, spec, SEED);
  shine(px, spec, W, H);
  return px;
}

if (process.env.CURVE_FIXTURE_WRITE) {
  const pictures = LINES.map((line) => ({
    line,
    rgba: Buffer.from(draw(line)).toString('base64'),
  }));
  const golden: Golden = { width: W, height: H, unit: UNIT, seed: SEED, pictures };
  writeFileSync(FILE, `${JSON.stringify(golden, null, 2)}\n`);
}

test('draws what the fixture has', () => {
  const golden: Golden = JSON.parse(readFileSync(FILE, 'utf8'));
  expect(golden.pictures.map(({ line }) => line)).toEqual(LINES);
  for (const { line, rgba } of golden.pictures) {
    const kept = Buffer.from(rgba, 'base64');
    // One step: a platform's cos can round a channel the other way.
    const worst = draw(line).reduce((most, v, i) => Math.max(most, Math.abs(v - kept[i])), 0);
    expect(worst, line).toBeLessThanOrEqual(1);
  }
});
