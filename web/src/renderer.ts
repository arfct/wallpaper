/**
 * Draws the wallpaper on the graphics processor, for the preview.
 * The picture a person downloads is drawn by `core`, which the fixture holds
 * to the other platforms; this is the same arithmetic with noise of its own,
 * after Android's live wallpaper (`OwnWallpaperService.kt`).
 */
import { NOISE, P3_TO_SRGB, type Spec, STEPS, unitFor } from './core/color';
import { AXES, bendOf, lay, needs, PHOTO_GLOW, PHOTO_LIT, PHOTO_SHADE } from './core/curve';
import { fitted, type PhotoPlace, type Size, WHOLE } from './core/place';
import {
  bendsBy,
  GLOW,
  KINDS,
  type Kind,
  LAMP,
  LIGHT_STEPS,
  light,
  RAKE,
  SETTLE,
  SIDE,
  start,
  tileWidth,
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
uniform vec2 photoSize;
uniform vec2 stretched;
uniform vec3 shown;
uniform float place;
uniform float depth;
uniform float bends;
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
    vec2 part = 0.5 + (on - size / 2.0 - m.xy * bends) / (size * zoom);
    part = 1.0 - abs(1.0 - mod(part, 2.0));
    float scale = max(size.x / photoSize.x, size.y / photoSize.y);
    vec3 b = texture(photo, shown.xy + (part - 0.5) * size / (photoSize * scale * shown.z)).rgb;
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

const SAMPLERS = ['colors', 'tile', 'lights', 'photo'] as const;
type Sampler = (typeof SAMPLERS)[number];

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

/** One tile asked for at a time, and only the latest of those asked for since. */
class Tiles {
  private worker = new Worker(new URL('./worker.ts', import.meta.url), { type: 'module' });
  private asked = '';
  private busy = false;
  private next?: { kind: Kind; width: number };

  constructor(private made: (tile: TileBytes) => void) {
    this.worker.onmessage = ({ data }: MessageEvent<TileBytes>) => {
      this.busy = false;
      this.made(data);
      if (this.next) this.send(this.next);
    };
  }

  ask(kind: Kind, width: number, again = false) {
    const key = `${kind} ${width}`;
    if (key === this.asked && !again) return;
    this.asked = key;
    if (this.busy) this.next = { kind, width };
    else this.send({ kind, width });
  }

  private send(job: Job) {
    this.next = undefined;
    this.busy = true;
    this.worker.postMessage(job);
  }
}

export class Renderer {
  private gl: WebGL2RenderingContext;
  private at: Record<string, WebGLUniformLocation | null> = {};
  private textures = {} as Record<Sampler, WebGLTexture>;
  private wide = false;
  private hasTile = false;
  private stale = true;
  /** What the lookups now on the processor were made from. */
  private made: { colors?: string; lights?: string; photo?: Photo; stretch?: string } = {};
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
    this.tiles = new Tiles(({ w, h, bytes }) => {
      this.bind('tile');
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, bytes);
      gl.generateMipmap(gl.TEXTURE_2D);
      this.hasTile = true;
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
    const program = gl.createProgram();
    for (const [type, source] of [
      [gl.VERTEX_SHADER, VERTEX],
      [gl.FRAGMENT_SHADER, FRAGMENT],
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
    gl.useProgram(program);
    const count = gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS) ?? 0;
    for (let i = 0; i < count; i++) {
      const { name } = gl.getActiveUniform(program, i)!;
      this.at[name] = gl.getUniformLocation(program, name);
    }
    SAMPLERS.forEach((name, unit) => {
      this.textures[name] = gl.createTexture();
      this.bind(name);
      gl.uniform1i(this.at[name], unit);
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
    gl.uniform1i(this.at.wide, this.wide ? 1 : 0);
    gl.uniformMatrix3fv(this.at.toSrgb, true, P3_TO_SRGB as number[]);
    this.made = {};
    this.hasTile = false;
    this.stale = true;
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

  /** Draws `spec`, over the part of `photo` at `shown` if there is one, at `w` by `h` pixels. */
  draw(spec: Spec, photo: Photo | undefined, w: number, h: number, shown: PhotoPlace = WHOLE) {
    const { gl, at, canvas, made } = this;
    if (w < 1 || h < 1 || gl.isContextLost()) return;
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
    gl.viewport(0, 0, w, h);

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
      const width = tileWidth(texture, unitFor(w, h));
      this.tiles.ask(texture.kind, width, this.stale);
      this.stale = false;
      const { across, down } = KINDS[texture.kind];
      const height = Math.max(Math.round((width * down) / across), 1);
      gl.uniform2f(at.tileSize, width, height);
      gl.uniform2f(at.start, ...start(texture.kind, width, height, w, h));
      gl.uniform1f(at.depth, texture.depth);
      gl.uniform1f(at.bends, bendsBy(texture, unitFor(w, h)));
    }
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
    gl.uniform1i(at.textured, texture && this.hasTile ? 1 : 0);
    const bend = bendOf(curve);
    // A photo that is flat has no slope to light.
    const slopes = (texture && this.hasTile) || (photo ? bend : curve || reflect);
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
      const { x, y, zoom } = shown;
      const shape = [sw, sh, curve?.axis, curve?.amount, x, y, zoom].join();
      if (made.stretch !== shape) {
        made.stretch = shape;
        const [pw, ph] = needs(curve, sw, sh);
        this.stretched = stretch(lay(cover(photo.small, pw, ph, shown), curve, sw, sh));
      }
      gl.uniform2f(at.stretched, this.stretched.low, this.stretched.span);
    }
    if (photo) {
      gl.uniform2f(at.photoSize, photo.w, photo.h);
      const { x, y, zoom } = fitted(shown, [photo.w, photo.h], needs(curve, w, h));
      gl.uniform3f(at.shown, x, y, zoom);
    }
    gl.uniform1i(at.blend, photo ? BLEND_KEYS.indexOf(wash?.blend ?? 'none') : -1);
    gl.uniform1f(at.amount, wash?.amount ?? 0);
    gl.uniform1f(at.saturation, wash?.saturation ?? 1);
    gl.uniform1f(at.noise, photo || gradient || texture || curve || reflect ? NOISE / 255 : 0);
    gl.uniform2f(at.size, w, h);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
}
