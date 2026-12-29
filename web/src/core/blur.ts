/**
 * Softens the photo seen through a texture. A port of it is in both kits'
 * `WallpaperBlur`, and `glass.json` holds the three to the same pictures.
 */

/** A photo, with one pixel for each `shrunk` by `shrunk` of the one it was made from. */
export interface Soft {
  px: Uint8ClampedArray<ArrayBuffer>;
  w: number;
  h: number;
  shrunk: number;
}

/** The least a blur is, in the pixels it is done at. One wider is done at fewer pixels, which none can see and which are quicker to bend. */
const LEAST = 0.9;

/** How many times fewer pixels each way a blur is done at. */
export const shrinks = (across: number, down: number): number =>
  Math.max(Math.floor(Math.min(across, down) / LEAST), 1);

/** `photo` blurred by `across` and `down`, each a Gaussian's standard deviation in its pixels. Past its edges it turns back. */
export function soften(
  photo: Uint8ClampedArray<ArrayBuffer>,
  w: number,
  h: number,
  across: number,
  down: number,
): Soft {
  const k = shrinks(across, down);
  const small = k > 1 ? shrink(photo, w, h, k) : { px: photo, w, h };
  // Taking the mean of k pixels and reading between the results blur it a little already.
  const left = (s: number) => Math.max(s * s - (k * k - 1) / 4, 0) / (k * k);
  const turned = blurLines(small.px, small.w, small.h, left(across));
  return {
    px: blurLines(turned, small.h, small.w, left(down)),
    w: small.w,
    h: small.h,
    shrunk: k,
  };
}

/** The mean of each `k` by `k` pixels, or of those there are at the far edges. */
function shrink(photo: Uint8ClampedArray, w: number, h: number, k: number) {
  const [sw, sh] = [Math.ceil(w / k), Math.ceil(h / k)];
  const px = new Uint8ClampedArray(sw * sh * 4).fill(255);
  const sums = new Float64Array(sw * 3);
  for (let y = 0; y < sh; y++) {
    sums.fill(0);
    const to = Math.min((y + 1) * k, h);
    for (let j = y * k; j < to; j++) {
      for (let x = 0, p = j * w * 4; x < sw; x++) {
        const end = (j * w + Math.min((x + 1) * k, w)) * 4;
        for (; p < end; p += 4) {
          sums[x * 3] += photo[p];
          sums[x * 3 + 1] += photo[p + 1];
          sums[x * 3 + 2] += photo[p + 2];
        }
      }
    }
    for (let x = 0; x < sw; x++) {
      const count = (to - y * k) * (Math.min((x + 1) * k, w) - x * k);
      for (let c = 0; c < 3; c++) px[(y * sw + x) * 4 + c] = sums[x * 3 + c] / count;
    }
  }
  return { px, w: sw, h: sh };
}

/** Each line blurred by three boxes, together near a Gaussian of `variance`. The picture comes out turned, its lines as columns, so doing it twice blurs both ways. */
function blurLines(px: Uint8ClampedArray, w: number, h: number, variance: number) {
  const out = new Uint8ClampedArray(w * h * 4).fill(255);
  const v = variance / 3;
  // Each box is whole for r pixels either side, and the next one out counts for a part, so any width can be had.
  const r = Math.floor((Math.sqrt(1 + 12 * v) - 1) / 2);
  const part = ((2 * r + 1) * (v - (r * (r + 1)) / 3)) / (2 * ((r + 1) * (r + 1) - v));
  const share = 1 / (2 * r + 1 + 2 * part);
  const step = r + 1;
  const long = w + 6 * step;
  // Where on the line each place is, turning back at its ends.
  const from = Int32Array.from({ length: long }, (_, i) => {
    const at = (((i - 3 * step) % (2 * w)) + 2 * w) % (2 * w);
    return (at < w ? at : 2 * w - 1 - at) * 4;
  });
  let a = new Float64Array(long);
  let b = new Float64Array(long);
  for (let y = 0; y < h; y++) {
    for (let c = 0; c < 3; c++) {
      const line = y * w * 4 + c;
      for (let i = 0; i < long; i++) a[i] = px[line + from[i]];
      for (let pass = 1; pass <= 3; pass++) {
        const first = pass * step;
        const end = long - first;
        let sum = 0;
        for (let i = first - r; i < first + r; i++) sum += a[i];
        for (let i = first; i < end; i++) {
          sum += a[i + r];
          b[i] = (sum + part * (a[i - step] + a[i + step])) * share;
          sum -= a[i - r];
        }
        [a, b] = [b, a];
      }
      for (let x = 0; x < w; x++) out[(x * h + y) * 4 + c] = a[x + 3 * step];
    }
  }
  return out;
}
