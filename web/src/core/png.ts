/** Writes Display P3 pixels as a PNG that says so. A canvas can too, but not in every browser. */

const CRC = Uint32Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c;
});

function chunk(type: string, data: Uint8Array): Uint8Array<ArrayBuffer> {
  const out = new Uint8Array(data.length + 12);
  const view = new DataView(out.buffer);
  view.setUint32(0, data.length);
  out.set(ascii(type), 4);
  out.set(data, 8);
  let crc = 0xffffffff;
  for (let i = 4; i < data.length + 8; i++) crc = CRC[(crc ^ out[i]) & 0xff] ^ (crc >>> 8);
  view.setUint32(data.length + 8, ~crc >>> 0);
  return out;
}

const ascii = (text: string) => Uint8Array.from(text, (c) => c.charCodeAt(0));

async function deflate(data: Uint8Array<ArrayBuffer>): Promise<Uint8Array<ArrayBuffer>> {
  const packed = new Blob([data]).stream().pipeThrough(new CompressionStream('deflate'));
  return new Uint8Array(await new Response(packed).arrayBuffer());
}

/** An ICC 4 profile for Display P3: its primaries adapted to D50, and sRGB's curve. */
export function profile(): Uint8Array<ArrayBuffer> {
  const fixed = (...values: number[]) => {
    const out = new DataView(new ArrayBuffer(values.length * 4));
    values.forEach((v, i) => {
      out.setInt32(i * 4, Math.round(v * 65536));
    });
    return [...new Uint8Array(out.buffer)];
  };
  const tag = (type: string, ...rest: number[]) => [...ascii(type), 0, 0, 0, 0, ...rest];
  const text = (value: string) => {
    const wide = [...value].flatMap((c) => [0, c.charCodeAt(0)]);
    const record = [0, 0, 0, 1, 0, 0, 0, 12, ...ascii('enUS'), 0, 0, 0, wide.length, 0, 0, 0, 28];
    return tag('mluc', ...record, ...wide);
  };
  const curve = tag(
    'para',
    0,
    3,
    0,
    0,
    ...fixed(2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045),
  );
  const tags: [string, number[]][] = [
    ['desc', text('Display P3')],
    ['cprt', text('Public domain')],
    ['wtpt', tag('XYZ ', ...fixed(0.9642, 1, 0.82491))],
    [
      'chad',
      tag(
        'sf32',
        ...fixed(
          1.04788,
          0.02292,
          -0.05022,
          0.02959,
          0.99048,
          -0.01707,
          -0.00925,
          0.01508,
          0.75168,
        ),
      ),
    ],
    ['rXYZ', tag('XYZ ', ...fixed(0.51512, 0.2412, -0.00105))],
    ['gXYZ', tag('XYZ ', ...fixed(0.29198, 0.69225, 0.04189))],
    ['bXYZ', tag('XYZ ', ...fixed(0.1571, 0.06657, 0.78407))],
    ['rTRC', curve],
    ['gTRC', curve],
    ['bTRC', curve],
  ];
  const start = 128 + 4 + tags.length * 12;
  const size = tags.reduce((sum, [, data]) => sum + Math.ceil(data.length / 4) * 4, start);
  const out = new Uint8Array(size);
  const view = new DataView(out.buffer);
  view.setUint32(0, size);
  view.setUint32(8, 0x04000000);
  out.set(ascii('mntrRGB XYZ '), 12);
  // 2026-01-01, a date the format requires.
  [2026, 1, 1].forEach((v, i) => {
    view.setUint16(24 + i * 2, v);
  });
  out.set(ascii('acsp'), 36);
  out.set(fixed(0.9642, 1, 0.82491), 68);
  view.setUint32(128, tags.length);
  let at = start;
  tags.forEach(([name, data], i) => {
    const entry = 132 + i * 12;
    out.set(ascii(name), entry);
    view.setUint32(entry + 4, at);
    view.setUint32(entry + 8, data.length);
    out.set(data, at);
    at += Math.ceil(data.length / 4) * 4;
  });
  return out;
}

export async function png(px: Uint8ClampedArray, w: number, h: number): Promise<Blob> {
  const header = new DataView(new ArrayBuffer(13));
  header.setUint32(0, w);
  header.setUint32(4, h);
  // 8 bits a channel, RGB: every pixel is opaque.
  header.setUint8(8, 8);
  header.setUint8(9, 2);
  // Each row is kept as it is: the noise leaves no difference between neighbors for a filter to save.
  const rows = new Uint8Array(h * (w * 3 + 1));
  let to = 0;
  for (let y = 0, from = 0; y < h; y++) {
    to++;
    for (let x = 0; x < w; x++, from += 4) {
      rows[to++] = px[from];
      rows[to++] = px[from + 1];
      rows[to++] = px[from + 2];
    }
  }
  const icc = await deflate(profile());
  const named = new Uint8Array([...ascii('Display P3'), 0, 0, ...icc]);
  return new Blob(
    [
      new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]),
      chunk('IHDR', new Uint8Array(header.buffer)),
      chunk('iCCP', named),
      chunk('IDAT', await deflate(rows)),
      chunk('IEND', new Uint8Array()),
    ],
    { type: 'image/png' },
  );
}
