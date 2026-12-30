/**
 * Sanzo Wada's palettes, from arfct/sanzo-wada-colors, for Random Colors.
 * The file has all 581; a gradient holds two or three colors, so only the
 * palettes of two or three are offered.
 */
import file from '@palettes/sanzo-wada.json?raw';
import { type Oklch, parse, type Spec } from './color';

/** Each palette offered, its colors in the book's order. */
export const PALETTES: Oklch[][] = Object.values(JSON.parse(file) as Record<string, string[]>)
  .filter(({ length }) => length === 2 || length === 3)
  .map((palette) => palette.map((hex) => parse(hex) as Oklch));

/** `spec` in `palette`'s colors from top to bottom, with the texture it has. */
const apply = (palette: Oklch[], spec: Spec): Spec => ({
  ...spec,
  first: palette[0],
  gradient: true,
  second: palette[palette.length - 1],
  mid: palette.length === 3 ? palette[1] : undefined,
  bias: 0.5,
});

const colors = ({ first, second, mid }: Spec) => JSON.stringify([first, second, mid]);

/** `palette` with the lighter of its ends on top, so Recolor keeps a photo's light and dark. */
const lit = (palette: Oklch[]): Oklch[] =>
  palette[0].l < palette[palette.length - 1].l ? [...palette].reverse() : palette;

/** `spec` in the colors of a palette other than the one it has, for Recolor with the lighter end on top. */
export function random(spec: Spec, recolor = false): Spec {
  const others = PALETTES.map((palette) => apply(recolor ? lit(palette) : palette, spec)).filter(
    (next) => colors(next) !== colors(spec),
  );
  return others[Math.floor(Math.random() * others.length)];
}
