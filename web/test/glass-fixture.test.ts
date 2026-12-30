/**
 * Holds a photo seen through a texture, and a Highlight on one, to `glass.json`,
 * as the Kotlin and the Swift are held to it. Written again with `GLASS_FIXTURE_WRITE=1 npm test`.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { hues, type Spec } from '../src/core/color';
import { AXES, needs } from '../src/core/curve';
import { read, write } from '../src/core/line';
import { behind, KIND_KEYS, shine } from '../src/core/texture';
import { applyWash } from '../src/core/wash';

interface Golden {
  width: number;
  height: number;
  unit: number;
  seed: number;
  /** The strip of hues, 0.15 vivid: L, C and H of each. */
  hues: number[][];
  pictures: { line: string; rgba: string }[];
}

const FILE = new URL('./glass.json', import.meta.url);
const [W, H, UNIT, SEED] = [24, 32, 0.5, 7];
const COLORS = 'gradient 0.85000 0.12000 80.000 0.40000 0.14000 300.000';
const LINES = [
  ...KIND_KEYS.map((kind) => `${COLORS} texture ${kind} 0.800 1.000 wash duotone 1.000`),
  ...KIND_KEYS.map((kind) => `${COLORS} texture ${kind} 1.000 0.700 reflect 0.600 wash tint 0.000`),
  ...AXES.flatMap((axis) =>
    [0.7, -0.6].map(
      (amount) =>
        `${COLORS} texture hammered 0.700 1.500 curve ${axis} ${amount.toFixed(3)} reflect 0.800 wash photo-soft-light 1.000`,
    ),
  ),
  // Blurred enough to be done at fewer pixels.
  ...['plaster', 'reeded', 'mosaic', 'hammered'].map(
    (kind) => `${COLORS} texture ${kind} 1.000 2.000 curve pillow 0.500 wash tint 0.000`,
  ),
  // None of the texture's own blur, part of it, and the most.
  ...['0.000', '0.500', '2.000'].map(
    (blur) => `${COLORS} texture plaster 1.000 1.000 wash tint 0.000 1.000 ${blur}`,
  ),
  `${COLORS} curve vertical 0.700 reflect 1.000 wash multiply 0.500`,
  `${COLORS} reflect 1.000 wash duotone 1.000`,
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
  expect(write(spec)).toBe(line);
  const px = applyWash(behind(photo(spec), spec, W, H, UNIT), W, H, spec, SEED);
  shine(px, spec, W, H, UNIT);
  return px;
}

const strip = () => hues(0.15).map(({ l, c, h }) => [l, c, h].map((v) => Number(v.toFixed(6))));

if (process.env.GLASS_FIXTURE_WRITE) {
  const pictures = LINES.map((line) => ({
    line,
    rgba: Buffer.from(draw(line)).toString('base64'),
  }));
  const golden: Golden = { width: W, height: H, unit: UNIT, seed: SEED, hues: strip(), pictures };
  writeFileSync(FILE, `${JSON.stringify(golden)}\n`);
}

test('draws what the fixture has', () => {
  const golden: Golden = JSON.parse(readFileSync(FILE, 'utf8'));
  expect(strip()).toEqual(golden.hues);
  expect(golden.pictures.map(({ line }) => line)).toEqual(LINES);
  for (const { line, rgba } of golden.pictures) {
    const kept = Buffer.from(rgba, 'base64');
    // One step: a platform's cos can round a channel the other way.
    const worst = draw(line).reduce((most, v, i) => Math.max(most, Math.abs(v - kept[i])), 0);
    expect(worst, line).toBeLessThanOrEqual(1);
  }
});
