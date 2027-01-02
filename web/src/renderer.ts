/**
 * Draws the wallpaper on the graphics processor, for the preview.
 * The picture a person downloads is drawn by `core`, which the fixture holds
 * to the other platforms; this is the same arithmetic with noise of its own,
 * after Android's live wallpaper (`OwnWallpaperService.kt`).
 */
import { NOISE, P3_TO_SRGB, type Spec, STEPS, unitFor } from './core/color';
import {
  AXES,
  bendOf,
  type Curve,
  lay,
  needs,
  PHOTO_GLOW,
  PHOTO_LIT,
  PHOTO_SHADE,
  sheet,
} from './core/curve';
import { bearing, fitted, type PhotoPlace, type Size, scaled, WHOLE } from './core/place';
import { isSheet } from './core/scatter';
import {
  bendsBy,
  blursBy,
  GLOW,
  keyOf,
  LAMP,
  LIGHT_STEPS,
  light,
  RAKE,
  SETTLE,
  type Shape,
  SIDE,
  SQUARE,
  STEEP,
  shapeOf,
  softened,
  squareOf,
  start,
  type Texture,
  WRAP,
} from './core/texture';
import { BLENDS, type Blend, LEVELS, LUMA, lookup, stretch } from './core/wash';
import { cover } from './pixels';
import type { Job, TileBytes } from './worker';

const BLEND_KEYS = Object.keys(BLENDS) as Blend[];
/** Color's table is coarser down the gradient than the picture's, to keep up with a drag. */
const PLACES = 33;
/** The most pixels a side of the photo the processor is given. */
const PHOTO_MOST = 2560;
/** The most a side of the copy Duotone's lightness is read from. */
const SMALL_MOST = 768;
/** The least a blur is, in the pixels it is drawn at: one wider is drawn at fewer. */
const BLUR_LEAST = 2;

const is = (blend: Blend) => `blend == ${BLEND_KEYS.indexOf(blend)}`;

const VERTEX = `#version 300 es
void main() {
  gl_Position = vec4(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0, 0.0, 1.0);
}`;

const FRAGMENT = `#version 300 es
precision highp float;
uniform sampler2D colors;
uniform sampler2D tile;
uniform sampler2D lights;
uniform sampler2D photo;
uniform vec2 size;
uniform vec2 tileSize;
uniform vec2 start;
uniform vec2 stretched;
uniform vec2 shown;
uniform mat2 reach;
uniform float place;
uniform float depth;
uniform float bends;
uniform float square;
uniform bool steep;
uniform int axis;
uniform float eye;
uniform float bow;
uniform float level;
uniform float way;
uniform float radius;
uniform float zoom;
uniform bool lit;
uniform bool placed;
uniform vec2 lamp;
uniform float reflected;
uniform float amount;
uniform float saturation;
uniform float noise;
uniform int blend;
uniform bool textured;
uniform bool wide;
uniform mat3 toSrgb;
out vec4 color;

const vec3 LUMA = vec3(${LUMA.join(', ')});

float hash(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

vec3 decode(vec3 v) { return mix(v / 12.92, pow((v + 0.055) / 1.055, vec3(2.4)), step(0.04045, v)); }
vec3 encode(vec3 v) { return mix(v * 12.92, 1.055 * pow(v, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, v)); }

vec3 along(float t) { return texture(colors, vec2((t * ${STEPS}.0 + 0.5) / ${STEPS + 1}.0, 0.5)).rgb; }

float glow(float along, float across) {
  vec2 d = vec2((along - ${GLOW.middle}) / ${GLOW.along}, across / ${GLOW.across});
  float near = max(1.0 - dot(d, d), 0.0);
  return near * near;
}

float boxes(vec2 n, float q) {
  return 1.0 - (1.0 - glow(-n.y * sign(q), n.x) * abs(q)) * (1.0 - glow(-n.x, n.y) * ${GLOW.side});
}

/** How a slope n, with its sheen, faces a light that far away: lampOver in texture.ts. */
float lampFace(vec3 n, vec2 away) {
  float far = min(length(away) / ${LAMP.reach}, 1.0);
  float dim = ${LAMP.dims} * sqrt(reflected) * far * far * (3.0 - 2.0 * far);
  return clamp(n.z - dot(n.xy, clamp(away / ${RAKE}, -1.0, 1.0)) - dim, -1.0, 1.0);
}

float lampGlow(vec2 n, vec2 away) {
  vec3 way = vec3(-away, ${LAMP.over}) / length(vec3(away, ${LAMP.over})) + vec3(0.0, 0.0, 1.0);
  float facing = dot(vec3(n, sqrt(max(1.0 - dot(n, n), 0.0))), normalize(way));
  return pow(max(facing, 0.0), ${LAMP.tight.toFixed(1)}) * sqrt(reflected);
}

vec3 softLight(vec3 b, vec3 s) {
  vec3 d = mix(((16.0 * b - 12.0) * b + 4.0) * b, sqrt(b), step(0.25, b));
  return mix(b - (1.0 - 2.0 * s) * b * (1.0 - b), b + (2.0 * s - 1.0) * (d - b), step(0.5, s));
}

vec3 washed(vec3 b, float t) {
  if (${is('none')}) return b;
  float l = pow(dot(LUMA, decode(b)), 1.0 / 3.0);
  if (${is('duotone')}) return along(clamp((l - stretched.x) / stretched.y, 0.0, 1.0));
  if (${is('color')}) return texture(colors, vec2((l * ${LEVELS}.0 + 0.5) / ${LEVELS + 1}.0, (t * ${PLACES - 1}.0 + 0.5) / ${PLACES}.0)).rgb;
  vec3 s = along(t);
  if (${is('multiply')}) return b * s;
  if (${is('screen')}) return b + s - b * s;
  if (${is('overlay')}) return mix(2.0 * b * s, 1.0 - 2.0 * (1.0 - b) * (1.0 - s), step(0.5, b));
  if (${is('soft-light')}) return softLight(b, s);
  if (${is('photo-soft-light')}) return softLight(s, b);
  return s;
}

/** How far along the sheet a line p along the bend meets it, how much wider it is there, and its lean: meets in curve.ts. */
vec3 meets(float p) {
  float a = way * p * eye;
  float turn = asin(clamp((p / radius + a * level) / sqrt(1.0 + a * a), -1.0, 1.0)) - atan(a);
  return vec3(radius * turn, 1.0 + way * radius * (level - cos(turn)) * bow, way * sin(turn));
}

/** A pixel's place on the sheet, from its middle, and its lean there: sheet in curve.ts. */
vec2 spot(vec2 off, out vec2 lean) {
  vec2 p = off / (size / 2.0);
  lean = vec2(0.0);
  if (axis < 0) return off;
  if (axis == 2) {
    vec2 s = p * p;
    float r = max(sqrt(max(s.x + s.y - s.x * s.y, 0.0)), 1e-3);
    vec3 m = meets(min(r, 1.0));
    lean = m.z / r * p * sqrt(1.0 - s.yx / 2.0);
    return off * m.x / r;
  }
  if (axis == 3) {
    vec3 u = meets(p.x);
    vec3 v = meets(p.y);
    vec2 l = vec2(u.z, v.z);
    lean = l * sqrt(max(1.0 - l.yx * l.yx, 0.0)) / sqrt(max(1.0 - l.x * l.x * l.y * l.y, 1e-6));
    return vec2(u.x, v.x) * size / 2.0;
  }
  vec3 m = meets(axis == 0 ? p.y : p.x);
  lean = axis == 0 ? vec2(0.0, m.z) : vec2(m.z, 0.0);
  return axis == 0 ? vec2(off.x * m.y, m.x * size.y / 2.0) : vec2(m.x * size.x / 2.0, off.y * m.y);
}

void main() {
  vec2 xy = vec2(gl_FragCoord.x, size.y - gl_FragCoord.y);
  float r = 2.0 * size.x;
  float dx = xy.x - size.x / 2.0;
  float sag = r - sqrt(r * r - dx * dx);
  float t = clamp(1.0 - (size.y - xy.y - sag) / size.y, 0.0, 1.0);
  vec2 bent;
  vec2 on = size / 2.0 + spot(xy - size / 2.0, bent);
  vec3 m = textured ? (texture(tile, (on + start) / tileSize).rgb * 255.0 - 128.0) / 127.0 * depth : vec3(0.0);
  vec3 c;
  if (blend >= 0) {
    // Seen through the texture: behind in texture.ts. Past the edges of the part that shows, the photo turns back.
    vec2 lean = depth > 0.0 ? m.xy / depth : m.xy;
    vec2 slope = steep ? m.xy * inversesqrt(max(1.0 - lean * lean, ${STEEP})) : m.xy;
    vec2 seen = on - slope * bends;
    vec2 middle = floor(size / 2.0);
    if (square > 0.0) seen = mix(on, (floor((on - middle) / square) + ${SQUARE.middle}) * square + middle, depth);
    vec2 part = 0.5 + (seen - size / 2.0) / (size * zoom);
    part = 1.0 - abs(1.0 - mod(part, 2.0));
    vec2 uv = shown + reach * (part - 0.5);
    // A square's edge is a jump in the photo and not a small copy of it.
    vec2 whole = size * zoom;
    vec3 b = (square > 0.0 ? textureGrad(photo, uv, reach * (dFdx(on) / whole), reach * (dFdy(on) / whole)) : texture(photo, uv)).rgb;
    c = mix(b, washed(b, t), amount);
    c = mix(vec3(dot(LUMA, c)), c, saturation);
  } else {
    c = along(t);
  }
  if (lit) {
    m.xy -= bent * dot(m.xy, bent) / (1.0 + sqrt(max(1.0 - dot(bent, bent), 0.0)));
    vec2 calm = m.xy * smoothstep(${SETTLE[0].toFixed(2)}, ${SETTLE[1].toFixed(2)}, length(m.xy)) + bent;
    m.xy += bent;
    float q = clamp((t - place) / ${RAKE}, -1.0, 1.0);
    float ux = -dx / r;
    float face = clamp((m.x * (ux * q + ${SIDE.toFixed(2)}) - m.y * sqrt(1.0 - ux * ux) * q + m.z), -1.0, 1.0);
    float box = 0.0;
    if (placed) {
      vec2 away = (xy - lamp * size) / size.y;
      face = lampFace(m, away);
      if (reflected > 0.0) box = lampGlow(calm, away);
    } else {
      box = boxes(calm, q) * reflected;
    }
    if (blend >= 0) {
      c = face > 0.0 ? c + (1.0 - c) * ${PHOTO_LIT} * face : c * (1.0 + ${PHOTO_SHADE} * face);
      c = mix(c, vec3(1.0), box * ${PHOTO_GLOW});
    } else {
    if (reflected > 0.0) {
      t = clamp(t + reflected * ${WRAP} * m.y, 0.0, 1.0);
      c = along(t);
    }
    vec2 at = vec2((t * ${LIGHT_STEPS}.0 + 0.5) / ${LIGHT_STEPS + 1}.0, face < 0.0 ? 0.75 : 0.25);
    c = mix(c, texture(lights, at).rgb, abs(face));
    c = mix(c, texture(lights, vec2(at.x, 0.25)).rgb, box * 0.9);
    }
  }
  if (!wide) c = encode(clamp(toSrgb * decode(clamp(c, 0.0, 1.0)), 0.0, 1.0));
  vec3 n = vec3(hash(xy), hash(xy + vec2(71.3, 53.9)), hash(xy + vec2(29.3, 61.1))) - 0.5;
  color = vec4(c + n * noise, 1.0);
}`;

/** Blurs a photo one way, across or down: `soften` in blur.ts. */
const BLUR = `#version 300 es
precision highp float;
uniform sampler2D photo;
uniform vec2 target;
uniform vec2 shown;
uniform mat2 reach;
uniform vec2 way;
out vec4 color;

void main() {
  vec2 at = gl_FragCoord.xy / target;
  // Half a deviation between reads, out to three: as near a Gaussian as eight bits show.
  vec2 dx = reach * vec2(max(1.0 / target.x, way.x / 2.0), 0.0);
  vec2 dy = reach * vec2(0.0, max(1.0 / target.y, way.y / 2.0));
  vec3 sum = vec3(0.0);
  float all = 0.0;
  for (int i = -6; i <= 6; i++) {
    float s = float(i) / 2.0;
    vec2 p = 1.0 - abs(1.0 - mod(at + s * way, 2.0));
    float share = exp(-s * s / 2.0);
    sum += textureGrad(photo, shown + reach * (p - 0.5), dx, dy).rgb * share;
    all += share;
  }
  color = vec4(sum / all, 1.0);
}`;

const SAMPLERS = ['colors', 'tile', 'lights', 'photo'] as const;
type Sampler = (typeof SAMPLERS)[number];

/** All of a texture. `reach` takes what is across and down the picture, from its middle, to the same on the photo, by columns. */
const ALL = { shown: [0.5, 0.5], reach: [1, 0, 0, 1] };
type Part = typeof ALL;

/** The part of a photo of `image` that a picture of `w` by `h` shows at `place`. */
function partOf(place: PhotoPlace, image: Size, w: number, h: number): Part {
  const scale = scaled(place, image, [w, h]);
  const [pw, ph] = [image[0] * scale, image[1] * scale];
  const [cos, sin] = bearing(place.turn);
  return {
    shown: [place.x, place.y],
    reach: [(cos * w) / pw, (-sin * w) / ph, (sin * h) / pw, (cos * h) / ph],
  };
}

/** A photo's pixels for the processor, and a small copy of it. */
export interface Photo {
  small: ImageBitmap;
  px: Uint8ClampedArray<ArrayBuffer>;
  w: number;
  h: number;
}

export async function photoFrom(bitmap: ImageBitmap): Promise<Photo> {
  const within = (most: number): Size => {
    const scale = Math.min(most / Math.max(bitmap.width, bitmap.height), 1);
    return [bitmap.width, bitmap.height].map((v) => Math.max(Math.round(v * scale), 1)) as Size;
  };
  const [w, h] = within(PHOTO_MOST);
  const [resizeWidth, resizeHeight] = within(SMALL_MOST);
  const small = await createImageBitmap(bitmap, {
    resizeWidth,
    resizeHeight,
    resizeQuality: 'high',
  });
  return { small, w, h, px: cover(bitmap, w, h) };
}

/** The most workers that draw one texture between them. */
const HANDS = 8;

/** One tile asked for at a time, and only the latest of those asked for since. One that never repeats is drawn in bands, each by a worker. */
class Tiles {
  private workers: Worker[] = [];
  private asked = '';
  /** The bands still to come. */
  private left = 0;
  private bytes = new Uint8Array();
  private next?: Shape;

  constructor(private made: (shape: Shape, bytes: Uint8Array<ArrayBuffer>) => void) {}

  ask(shape: Shape, again = false) {
    const key = keyOf(shape);
    if (key === this.asked && !again) return;
    this.asked = key;
    if (this.left) this.next = shape;
    else this.send(shape);
  }

  private send(shape: Shape) {
    this.next = undefined;
    const { w, h } = shape;
    // One is left for the page.
    const hands = Math.min(Math.max(navigator.hardwareConcurrency - 1, 1), HANDS, h);
    const bands = isSheet(shape.kind) ? hands : 1;
    this.bytes = new Uint8Array(w * h * 4);
    this.left = bands;
    for (let i = 0; i < bands; i++) {
      const [from, to] = [i, i + 1].map((n) => Math.floor((n * h) / bands));
      this.workers[i] ??= this.hire();
      this.workers[i].postMessage({ shape, from, to } satisfies Job);
    }
  }

  private hire(): Worker {
    const worker = new Worker(new URL('./worker.ts', import.meta.url), { type: 'module' });
    worker.onmessage = ({ data: { shape, from, bytes } }: MessageEvent<TileBytes>) => {
      this.bytes.set(bytes, from * shape.w * 4);
      this.left--;
      if (this.left) return;
      this.made(shape, this.bytes);
      this.bytes = new Uint8Array();
      if (this.next) this.send(this.next);
    };
    return worker;
  }
}

/** A program and where its uniforms are. */
interface Program {
  program: WebGLProgram;
  at: Record<string, WebGLUniformLocation | null>;
}

export class Renderer {
  private gl: WebGL2RenderingContext;
  private main!: Program;
  private blur!: Program;
  /** The photo once blurred across, and once blurred both ways, each with what draws into it. */
  private soft: { texture: WebGLTexture; frame: WebGLFramebuffer }[] = [];
  private textures = {} as Record<Sampler, WebGLTexture>;
  private wide = false;
  /** What the tile now on the processor is. */
  private held?: Shape;
  private stale = true;
  /** What the lookups now on the processor were made from. */
  private made: {
    colors?: string;
    lights?: string;
    photo?: Photo;
    stretch?: string;
    soft?: string;
  } = {};
  private place = 0;
  private stretched = { low: 0, span: 1 };
  private tiles: Tiles;

  /** `redraw` is called when a tile arrives or the processor's context comes back. */
  constructor(
    readonly canvas: HTMLCanvasElement | OffscreenCanvas,
    redraw: () => void,
  ) {
    const gl = canvas.getContext('webgl2', {
      alpha: false,
      antialias: false,
      depth: false,
    }) as WebGL2RenderingContext | null;
    if (!gl) throw new Error('no WebGL 2');
    this.gl = gl;
    this.tiles = new Tiles((shape, bytes) => {
      const { w, h } = shape;
      this.bind('tile');
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, bytes);
      gl.generateMipmap(gl.TEXTURE_2D);
      this.held = shape;
      redraw();
    });
    this.start();
    canvas.addEventListener('webglcontextlost', (e) => e.preventDefault());
    canvas.addEventListener('webglcontextrestored', () => {
      this.start();
      redraw();
    });
  }

  private start() {
    const { gl } = this;
    if ('drawingBufferColorSpace' in gl) gl.drawingBufferColorSpace = 'display-p3';
    this.wide = gl.drawingBufferColorSpace === 'display-p3';
    this.blur = this.program(BLUR);
    gl.useProgram(this.blur.program);
    gl.uniform1i(this.blur.at.photo, SAMPLERS.indexOf('photo'));
    this.main = this.program(FRAGMENT);
    const { at } = this.main;
    gl.useProgram(this.main.program);
    SAMPLERS.forEach((name, unit) => {
      this.textures[name] = gl.createTexture();
      this.bind(name);
      gl.uniform1i(at[name], unit);
      const wrap = name === 'tile' ? gl.REPEAT : gl.CLAMP_TO_EDGE;
      const mipped = name === 'tile' || name === 'photo';
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrap);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrap);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(
        gl.TEXTURE_2D,
        gl.TEXTURE_MIN_FILTER,
        mipped ? gl.LINEAR_MIPMAP_LINEAR : gl.LINEAR,
      );
    });
    // Where the sheet turns away its pattern closes up one way only.
    const sharp = gl.getExtension('EXT_texture_filter_anisotropic');
    if (sharp) {
      for (const name of ['tile', 'photo'] as const) {
        this.bind(name);
        gl.texParameterf(gl.TEXTURE_2D, sharp.TEXTURE_MAX_ANISOTROPY_EXT, 16);
      }
    }
    this.soft = [0, 1].map(() => {
      const texture = gl.createTexture();
      gl.activeTexture(gl.TEXTURE0 + SAMPLERS.indexOf('photo'));
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.MIRRORED_REPEAT);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.MIRRORED_REPEAT);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      if (sharp) gl.texParameterf(gl.TEXTURE_2D, sharp.TEXTURE_MAX_ANISOTROPY_EXT, 16);
      return { texture, frame: gl.createFramebuffer() };
    });
    gl.uniform1i(at.wide, this.wide ? 1 : 0);
    gl.uniformMatrix3fv(at.toSrgb, true, P3_TO_SRGB as number[]);
    this.made = {};
    this.held = undefined;
    this.stale = true;
  }

  private program(fragment: string): Program {
    const { gl } = this;
    const program = gl.createProgram();
    for (const [type, source] of [
      [gl.VERTEX_SHADER, VERTEX],
      [gl.FRAGMENT_SHADER, fragment],
    ] as const) {
      const shader = gl.createShader(type)!;
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS) && !gl.isContextLost()) {
        throw new Error(gl.getShaderInfoLog(shader) ?? 'shader');
      }
    }
    gl.linkProgram(program);
    const at: Program['at'] = {};
    const count = gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS) ?? 0;
    for (let i = 0; i < count; i++) {
      const { name } = gl.getActiveUniform(program, i)!;
      at[name] = gl.getUniformLocation(program, name);
    }
    return { program, at };
  }

  /** Blurs the part of the photo that shows, `part`, as `texture` does, by `amount` of its own blur, and leaves it bound in the photo's place. It is kept until something it was made from changes. */
  private soften(
    texture: Texture,
    curve: Curve | undefined,
    w: number,
    h: number,
    part: Part,
    amount?: number,
  ) {
    const { gl, made, blur, soft } = this;
    const [pw, ph] = needs(curve, w, h);
    const scale = pw / (w * (bendOf(curve)?.zoom ?? 1));
    const by = blursBy(texture, unitFor(w, h), amount) * scale;
    const fewer = Math.max(by / BLUR_LEAST, 1);
    const [sw, sh] = [Math.ceil(pw / fewer), Math.ceil(ph / fewer)];
    const key = [pw, ph, by, ...part.shown, ...part.reach].join();
    if (made.soft !== key) {
      made.soft = key;
      gl.useProgram(blur.program);
      gl.viewport(0, 0, sw, sh);
      gl.uniform2f(blur.at.target, sw, sh);
      this.bind('photo');
      soft.forEach(({ texture, frame }, i) => {
        gl.bindTexture(gl.TEXTURE_2D, texture);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, sw, sh, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
        gl.bindFramebuffer(gl.FRAMEBUFFER, frame);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0);
        gl.bindTexture(gl.TEXTURE_2D, i ? soft[0].texture : this.textures.photo);
        const { shown, reach } = i ? ALL : part;
        gl.uniform2fv(blur.at.shown, shown);
        gl.uniformMatrix2fv(blur.at.reach, false, reach);
        gl.uniform2f(blur.at.way, i ? 0 : by / pw, i ? by / ph : 0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        gl.bindTexture(gl.TEXTURE_2D, texture);
      });
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.useProgram(this.main.program);
    }
    gl.activeTexture(gl.TEXTURE0 + SAMPLERS.indexOf('photo'));
    gl.bindTexture(gl.TEXTURE_2D, soft[1].texture);
  }

  private bind(name: Sampler) {
    this.gl.activeTexture(this.gl.TEXTURE0 + SAMPLERS.indexOf(name));
    this.gl.bindTexture(this.gl.TEXTURE_2D, this.textures[name]);
  }

  private table(name: Sampler, w: number, h: number, colors: Float32Array) {
    const { gl } = this;
    this.bind(name);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB16F, w, h, 0, gl.RGB, gl.FLOAT, colors);
  }

  /** `shape`, at fewer pixels if it is more than the processor takes. */
  private fitting(shape: Shape): Shape {
    const most = this.gl.getParameter(this.gl.MAX_TEXTURE_SIZE) as number;
    const share = most / Math.max(shape.w, shape.h);
    if (share >= 1 || !isSheet(shape.kind)) return shape;
    const [w, h] = [shape.w, shape.h].map((n) => Math.floor(n * share));
    return { ...shape, w, h, scale: shape.scale * share };
  }

  /** Lays the tile now held over a picture `w` by `h` whose texture has `scale` pixels a point. Until `shape` is drawn, one that never repeats is the last one, made larger or smaller from the middle. */
  private lay(shape: Shape, w: number, h: number, scale: number) {
    const { gl } = this;
    const { at } = this.main;
    const held = this.held ?? shape;
    if (!isSheet(held.kind)) {
      const { w: tw, h: th } = held.kind === shape.kind ? shape : held;
      gl.uniform2f(at.tileSize, tw, th);
      gl.uniform2f(at.start, ...start(held.kind, tw, th, w, h));
      return;
    }
    const by = held.kind === shape.kind ? scale / held.scale : 1;
    gl.uniform2f(at.tileSize, held.w * by, held.h * by);
    const from = (n: number, all: number) => Math.floor(n / 2) * by - Math.floor(all / 2);
    gl.uniform2f(at.start, from(held.w, w), from(held.h, h));
  }

  /** Draws `spec`, over the part of `photo` at `shown` if there is one, at `w` by `h` pixels. */
  draw(spec: Spec, photo: Photo | undefined, w: number, h: number, shown: PhotoPlace = WHOLE) {
    const { gl, canvas, made } = this;
    const { at } = this.main;
    if (w < 1 || h < 1 || gl.isContextLost()) return;
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }

    const { first, gradient, second, mid, bias, texture, curve, reflect } = spec;
    const wash = photo && spec.wash;
    const colors = JSON.stringify([first, gradient, second, mid, bias]);
    const blend = wash?.blend ?? 'tint';
    // Every blend but these two looks up the plain gradient.
    const own = blend === 'duotone' || blend === 'color' ? blend : '';
    if (made.colors !== colors + own) {
      made.colors = colors + own;
      if (own === 'color') this.table('colors', LEVELS + 1, PLACES, lookup(spec, own, PLACES));
      else this.table('colors', STEPS + 1, 1, lookup(spec, blend));
    }

    if (texture) {
      const shape = this.fitting(shapeOf(texture, curve, w, h, unitFor(w, h)));
      this.tiles.ask(shape, this.stale);
      this.stale = false;
      this.lay(shape, w, h, texture.size * unitFor(w, h));
      gl.uniform1f(at.depth, texture.depth);
      gl.uniform1f(at.bends, bendsBy(texture, unitFor(w, h)));
      gl.uniform1f(at.square, squareOf(texture, unitFor(w, h)));
      gl.uniform1i(at.steep, texture.kind === 'reeded' ? 1 : 0);
    } else gl.uniform1f(at.square, 0);
    if (texture || curve || reflect) {
      if (made.lights !== colors) {
        made.lights = colors;
        const { place, lit, shade } = light(spec);
        const both = new Float32Array(lit.length * 2);
        both.set(lit);
        both.set(shade, lit.length);
        this.table('lights', LIGHT_STEPS + 1, 2, both);
        this.place = place;
      }
      gl.uniform1f(at.place, this.place);
    }
    gl.uniform1i(at.textured, texture && this.held ? 1 : 0);
    const bend = bendOf(curve);
    // A photo that is flat has no slope to light.
    const slopes = (texture && this.held) || (photo ? bend : curve || reflect);
    gl.uniform1i(at.lit, slopes ? 1 : 0);
    gl.uniform1i(at.placed, spec.light ? 1 : 0);
    gl.uniform2f(at.lamp, ...(spec.light ?? [0, 0]));
    gl.uniform1f(at.reflected, reflect ?? 0);
    gl.uniform1i(at.axis, bend ? AXES.indexOf(bend.axis) : -1);
    gl.uniform1f(at.eye, bend?.eye ?? 0);
    gl.uniform1f(at.bow, bend?.bow ?? 0);
    gl.uniform1f(at.level, bend?.level ?? 1);
    gl.uniform1f(at.way, bend?.way ?? 1);
    gl.uniform1f(at.radius, bend?.radius ?? 1);
    gl.uniform1f(at.zoom, bend?.zoom ?? 1);

    if (photo && made.photo !== photo) {
      made.photo = photo;
      made.stretch = undefined;
      made.soft = undefined;
      this.bind('photo');
      const bytes = new Uint8Array(photo.px.buffer);
      gl.texImage2D(
        gl.TEXTURE_2D,
        0,
        gl.RGBA8,
        photo.w,
        photo.h,
        0,
        gl.RGBA,
        gl.UNSIGNED_BYTE,
        bytes,
      );
      gl.generateMipmap(gl.TEXTURE_2D);
    }
    if (photo && blend === 'duotone') {
      // The lightness is stretched over the part of the photo that shows.
      const [sw, sh] = w > h ? [256, Math.ceil((256 * h) / w)] : [Math.ceil((256 * w) / h), 256];
      const { x, y, zoom, turn } = shown;
      const shape: unknown[] = [sw, sh, curve?.axis, curve?.amount, x, y, zoom, turn];
      if (texture) shape.push(texture.kind, texture.depth, texture.size, wash?.blur);
      const key = shape.join();
      if (made.stretch !== key) {
        made.stretch = key;
        const [pw, ph] = needs(curve, sw, sh);
        const small = cover(photo.small, pw, ph, shown);
        const soft = texture?.depth
          ? softened(small, texture, curve, sw, sh, wash?.blur)
          : undefined;
        const on = sheet(curve, sw, sh);
        this.stretched = stretch(on ? lay(small, curve, sw, sh, on, soft) : (soft?.px ?? small));
      }
      gl.uniform2f(at.stretched, this.stretched.low, this.stretched.span);
    }
    if (photo) {
      const own: Size = [photo.w, photo.h];
      let part = partOf(fitted(shown, own, needs(curve, w, h)), own, w, h);
      if (texture?.depth) {
        this.soften(texture, curve, w, h, part, wash?.blur);
        // Only the part that shows is in it.
        part = ALL;
      } else this.bind('photo');
      gl.uniform2fv(at.shown, part.shown);
      gl.uniformMatrix2fv(at.reach, false, part.reach);
    }
    gl.uniform1i(at.blend, photo ? BLEND_KEYS.indexOf(wash?.blend ?? 'none') : -1);
    gl.uniform1f(at.amount, wash?.amount ?? 0);
    gl.uniform1f(at.saturation, wash?.saturation ?? 1);
    gl.uniform1f(at.noise, photo || gradient || texture || curve || reflect ? NOISE / 255 : 0);
    gl.uniform2f(at.size, w, h);
    gl.viewport(0, 0, w, h);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
}
