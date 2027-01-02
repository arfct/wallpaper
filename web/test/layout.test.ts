import { expect, test } from 'vitest';
import type { Size } from '../src/core/place';
import { layout, pickerTop, type Rect } from '../src/layout';

const NONE = { top: 0, right: 0, bottom: 0, left: 0 };
const WINDOWS: Size[] = [
  [320, 568],
  [375, 553],
  [375, 620],
  [390, 844],
  [568, 320],
  [844, 390],
  [820, 1180],
  [1440, 500],
  [1440, 900],
  [2560, 1300],
];
const SHAPES: Size[] = [
  [1206, 2622],
  [2064, 2752],
  [3840, 2160],
];
const CASES = WINDOWS.flatMap((window) =>
  SHAPES.flatMap((shape) => [1, 2].map((rows) => ({ window, shape, rows }))),
);
const apart = (a: Rect, b: Rect) =>
  a.x + a.w <= b.x || b.x + b.w <= a.x || a.y + a.h <= b.y || b.y + b.h <= a.y;

test.each(CASES)(
  'nothing is over anything else: $window $shape $rows',
  ({ window, shape, rows }) => {
    const { preview, buttons, controls, picker } = layout(window, NONE, shape, rows, false);
    // Seven buttons and the gaps between them.
    const round = { ...buttons, w: buttons.size, h: 7 * buttons.size + 6 * buttons.gap };
    const parts = [preview, round, controls];
    for (const part of parts) {
      expect(part.x).toBeGreaterThanOrEqual(0);
      expect(part.y).toBeGreaterThanOrEqual(0);
      expect(part.x + part.w).toBeLessThanOrEqual(window[0]);
      expect(part.y + part.h).toBeLessThanOrEqual(window[1]);
    }
    expect(apart(preview, round)).toBe(true);
    expect(apart(preview, controls)).toBe(true);
    expect(apart(round, controls)).toBe(true);
    expect(preview.w / preview.h).toBeCloseTo(shape[0] / shape[1]);
    expect(controls.w).toBeGreaterThanOrEqual(280);
    expect(picker.w).toBeGreaterThan(100);
  },
);

test.each(CASES)('a full preview fills the window: $window $rows', ({ window, shape, rows }) => {
  const all = layout(window, NONE, shape, rows, true);
  expect(all.preview).toEqual({ x: 0, y: 0, w: window[0], h: window[1] });
  expect(all.sheet.x).toBeGreaterThanOrEqual(0);
  expect(all.sheet.y + all.sheet.h).toBeLessThanOrEqual(window[1]);
  expect(all.dots.bottom).toBeGreaterThan(all.dots.top);
  expect(pickerTop(all, all.dots.bottom)).toBeGreaterThanOrEqual(0);
});
