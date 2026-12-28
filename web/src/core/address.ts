/**
 * The page's address: the line the apps keep, its spaces as underscores, and
 * after it where the light was put, which the line can't hold.
 */
import { clamp, type Spec } from './color';
import { read, write } from './line';

export function writeAddress(spec: Spec): string {
  const line = write(spec).replaceAll(' ', '_');
  return spec.light ? `${line}&light=${spec.light.map((v) => v.toFixed(3)).join(',')}` : line;
}

/** What an address holds, without a photo's wash: a photo stays on its device. */
export function readAddress(address: string): Spec | undefined {
  let text = address.replace(/^#/, '');
  try {
    text = decodeURIComponent(text);
  } catch {
    // Not one this page wrote.
    return undefined;
  }
  const [line, ...rest] = text.split('&');
  const spec = read(line.replaceAll('_', ' '));
  if (!spec) return undefined;
  delete spec.wash;
  const words = rest.find((part) => part.startsWith('light='))?.slice(6);
  const [x, y, ...more] = words?.split(',').map((v) => (v ? Number(v) : Number.NaN)) ?? [];
  if (Number.isFinite(x) && Number.isFinite(y) && !more.length) spec.light = [clamp(x), clamp(y)];
  return spec;
}
