/**
 * A wallpaper as one line, the one Android and the Apple apps keep: `solid` or
 * `gradient`, the colors as L C H, then `mid` with its L C H and bias, then
 * `texture` with its key, depth and size, then `curve` with its axis and amount
 * (Android doesn't have it), then `wash` with its blend, amount,
 * and saturation where it is not 1, and after that the photo's blur where that is not 1.
 */

import { BIAS_MAX, BIAS_MIN, clamp, type Oklch, type Spec } from './color';
import { AXES } from './curve';
import { isKind, SIZE_MAX, SIZE_MIN } from './texture';
import { BLENDS, BLUR_MAX, isBlend, SATURATION_MAX } from './wash';

const lch = ({ l, c, h }: Oklch) => `${l.toFixed(5)} ${c.toFixed(5)} ${h.toFixed(3)}`;

export function write(spec: Spec): string {
  const parts = [spec.gradient ? 'gradient' : 'solid', lch(spec.first)];
  if (spec.second) {
    parts.push(lch(spec.second));
    if (spec.mid) parts.push('mid', lch(spec.mid), spec.bias.toFixed(3));
  }
  if (spec.texture) {
    const { kind, depth, size } = spec.texture;
    parts.push('texture', kind, depth.toFixed(3), size.toFixed(3));
  }
  if (spec.curve) parts.push('curve', spec.curve.axis, spec.curve.amount.toFixed(3));
  if (spec.reflect) parts.push('reflect', spec.reflect.toFixed(3));
  if (spec.wash) {
    const { blend, amount, saturation, blur = 1 } = spec.wash;
    parts.push('wash', blend, amount.toFixed(3));
    if (saturation !== 1 || blur !== 1) parts.push(saturation.toFixed(3));
    if (blur !== 1) parts.push(blur.toFixed(3));
  }
  return parts.join(' ');
}

/** The words before `key` and those after it, if it is there. */
function split(words: string[], key: string): [string[], string[] | undefined] {
  const at = words.indexOf(key);
  return at < 0 ? [words, undefined] : [words.slice(0, at), words.slice(at + 1)];
}

function numbers(words: string[]): number[] | undefined {
  const all = words.map(Number);
  return all.every(Number.isFinite) ? all : undefined;
}

/** The spec a line keeps; undefined when it isn't one. A texture this version doesn't know is left out, and its colors kept. */
export function read(line: string): Spec | undefined {
  const [colored, washed] = split(line.split(/\s+/).filter(Boolean), 'wash');
  const [bent, reflected] = split(colored, 'reflect');
  const [surfaced, curved] = split(bent, 'curve');
  const [before, textured] = split(surfaced, 'texture');
  const [[kind, ...rest], mid] = split(before, 'mid');
  if (kind !== 'gradient' && kind !== 'solid') return undefined;
  const colors = numbers(rest);
  if (colors?.length !== 3 && colors?.length !== 6) return undefined;
  const [l, c, h, l2, c2, h2] = colors;
  const spec: Spec = { first: { l, c, h }, gradient: kind === 'gradient', bias: 0.5 };
  if (colors.length === 6) spec.second = { l: l2, c: c2, h: h2 };
  if (textured) {
    const [key, ...values] = textured;
    const [depth, size] = numbers(values) ?? [];
    if (values.length !== 2 || depth === undefined) return undefined;
    if (isKind(key)) {
      spec.texture = { kind: key, depth: clamp(depth), size: clamp(size, SIZE_MIN, SIZE_MAX) };
    }
  }
  if (reflected) {
    const [amount] = numbers(reflected) ?? [];
    if (reflected.length !== 1 || amount === undefined) return undefined;
    spec.reflect = clamp(amount);
  }
  if (curved) {
    const [axis, ...values] = curved;
    const [amount] = numbers(values) ?? [];
    if (values.length !== 1 || amount === undefined) return undefined;
    const known = AXES.find((a) => a === axis);
    if (!known) return undefined;
    spec.curve = { axis: known, amount: clamp(amount, -1, 1) };
  }
  if (mid) {
    const values = numbers(mid);
    if (values?.length !== 4) return undefined;
    spec.mid = { l: values[0], c: values[1], h: values[2] };
    spec.bias = clamp(values[3], BIAS_MIN, BIAS_MAX);
  }
  if (washed) {
    const [blend, ...rest] = washed;
    const values = numbers(rest);
    if (!blend || !isBlend(blend) || !values) return undefined;
    spec.wash = {
      blend,
      amount: clamp(values[0] ?? BLENDS[blend].amount),
      saturation: clamp(values[1] ?? 1, 0, SATURATION_MAX),
    };
    if (values[2] !== undefined) spec.wash.blur = clamp(values[2], 0, BLUR_MAX);
  }
  return spec;
}
