/** What the editor has chosen so far, after the Apple apps' `WallpaperEditorModel.swift`. */
import {
  BIAS_MAX,
  BIAS_MIN,
  bottom,
  clamp,
  colorAt,
  type Hsv,
  hsv,
  isAuto,
  middle,
  type Oklch,
  okhsv,
  type Pick,
  pick,
  pickColor,
  type Spec,
  top,
} from './core/color';
import type { Curve } from './core/curve';
import { random } from './core/palettes';
import { KINDS, type Kind, type Texture } from './core/texture';
import { BLENDS, type Blend, type Wash } from './core/wash';
import type { Photo } from './renderer';

export type Stop = 'top' | 'middle' | 'bottom';
export type Type = 'solid' | 'auto' | 'custom';

const same = (a: Oklch, b: Oklch) => a.l === b.l && a.c === b.c && a.h === b.h;
const whole = (): Wash => ({ blend: 'duotone', amount: 1, saturation: 1 });

export class Editor {
  /** The colors and texture alone; the wash is beside them. */
  spec: Spec;
  stop: Stop = 'top';
  /** The color as the field holds it, kept beside the color so black and the grays remember their hue. */
  pick: Pick;
  photo?: Photo;
  wash = whole();
  /** The saturation last touched along the field's bottom, where every one is black. */
  private touched?: number;
  /** The colors Custom had when it was left, and the color it left in their place: Custom brings them back while that one is unchanged. */
  private left?: { spec: Spec; color: Oklch };
  private strengths: Partial<Record<Blend, number>> = {};
  private lastTexture: Texture = { kind: 'damask', depth: 0.6, size: 1 };

  constructor(spec: Spec) {
    this.spec = { ...spec, wash: undefined };
    this.pick = pick(spec.first, spec.first.h);
  }

  /** The colors with the wash, when there is a photo to wash. */
  get look(): Spec {
    return this.photo ? { ...this.spec, wash: this.wash } : this.spec;
  }

  get type(): Type {
    if (!this.spec.gradient) return 'solid';
    return isAuto(this.spec) ? 'auto' : 'custom';
  }

  set type(next: Type) {
    const from = this.spec;
    const was = this.type;
    if (next === was) return;
    const spec: Spec = { ...from, gradient: next !== 'solid' };
    if (next === 'custom') {
      if (this.left && same(this.left.color, from.first)) {
        const { first, second, mid, bias } = this.left.spec;
        Object.assign(spec, { first, second, mid, bias });
      } else if (was === 'auto') {
        Object.assign(spec, { first: top(from), second: bottom(from), mid: from.first, bias: 0.5 });
      } else {
        spec.second = bottom(from);
      }
    } else {
      // Auto's one color is the middle of its gradient.
      if (next === 'auto' && was === 'custom') spec.first = colorAt(from, from.bias);
      Object.assign(spec, { second: undefined, mid: undefined, bias: 0.5 });
    }
    if (was === 'custom') this.left = { spec: from, color: spec.first };
    this.spec = spec;
    this.choose(next === 'custom' ? 'bottom' : 'top');
  }

  get middleColor(): Oklch {
    return middle(this.spec) ?? colorAt(this.spec, this.spec.bias);
  }

  get bottomColor(): Oklch {
    return this.spec.gradient ? bottom(this.spec) : this.spec.first;
  }

  choose(next: Stop) {
    this.stop = next;
    let color = this.spec.first;
    if (next === 'bottom') color = this.bottomColor;
    if (next === 'middle') {
      color = this.middleColor;
      this.spec = { ...this.spec, mid: color };
    }
    this.pick = pick(color, this.pick.h);
  }

  /** Where the color is on the field. */
  get place(): Hsv {
    const at = hsv(pickColor(this.pick), this.pick.h);
    return at.v < 1e-3 && this.touched !== undefined ? { ...at, s: this.touched } : at;
  }

  move({ s, v }: Hsv) {
    this.touched = clamp(s);
    this.take(okhsv(this.pick.h, clamp(s), clamp(v)), this.pick.h);
  }

  moveHue(hue: number) {
    const { s, v } = this.place;
    this.take(okhsv(hue, s, v), hue);
  }

  private take(next: Oklch, hue: number) {
    this.pick = { ...pick(next, hue), h: hue };
    const color = pickColor(this.pick);
    if (this.stop === 'top') this.spec = { ...this.spec, first: color };
    else if (this.stop === 'middle') this.spec = { ...this.spec, mid: color };
    else this.spec = { ...this.spec, gradient: true, second: color };
  }

  moveBias(bias: number) {
    if (this.stop !== 'middle') this.choose('middle');
    this.spec = { ...this.spec, bias: clamp(bias, BIAS_MIN, BIAS_MAX) };
  }

  removeMiddle() {
    this.spec = { ...this.spec, mid: undefined, bias: 0.5 };
    this.choose('bottom');
  }

  /** Turns the gradient over. Auto's becomes three chosen colors, since its own run from light to dark. */
  swap() {
    const from = this.spec;
    if (!from.gradient) return;
    const auto = this.type === 'auto';
    this.spec = {
      ...from,
      first: bottom(from),
      second: top(from),
      mid: auto ? from.first : from.mid,
      bias: 1 - from.bias,
    };
    this.choose(this.stop);
  }

  /** Puts another palette in the colors' place, over the same texture or photo. */
  randomize() {
    this.spec = random(this.spec);
    this.choose('top');
  }

  get texture(): Texture | undefined {
    return this.spec.texture;
  }

  /** Puts a texture on the colors, or over the photo: the last one there was. */
  addTexture() {
    this.spec = { ...this.spec, texture: this.lastTexture };
  }

  changeTexture(change: { kind?: Kind; depth?: number; size?: number }) {
    if (!this.spec.texture) return;
    this.spec = { ...this.spec, texture: { ...this.spec.texture, ...change } };
  }

  /** Bends the sheet along `axis`, by as much as it was, or lays it flat. */
  bend(axis?: Curve['axis']) {
    const amount = this.spec.curve?.amount ?? 0.5;
    this.spec = { ...this.spec, curve: axis && { axis, amount } };
  }

  /** Lights the slopes as much as suits the texture: glass and metal shine more than cloth. */
  addHighlight() {
    const { texture } = this.spec;
    this.highlight = (texture && KINDS[texture.kind].shine) || 0.5;
  }

  /** The Highlight's strength, or none. */
  set highlight(reflect: number | undefined) {
    this.spec = { ...this.spec, reflect };
  }

  set curve(amount: number) {
    if (this.spec.curve) this.spec = { ...this.spec, curve: { ...this.spec.curve, amount } };
  }

  set blend(next: Blend) {
    this.strengths[this.wash.blend] = this.wash.amount;
    this.wash = { ...this.wash, blend: next, amount: this.strengths[next] ?? BLENDS[next].amount };
  }

  set strength(amount: number) {
    this.wash = { ...this.wash, amount };
  }

  /** Puts a photo behind the texture, if there is one, in another photo's place: it starts as Duotone, whole. */
  load(photo: Photo) {
    this.removePhoto();
    this.photo = photo;
  }

  removeTexture() {
    this.lastTexture = this.spec.texture ?? this.lastTexture;
    this.spec = { ...this.spec, texture: undefined };
  }

  removePhoto() {
    this.photo?.bitmap.close();
    this.photo = undefined;
    this.wash = whole();
    this.strengths = {};
  }
}
