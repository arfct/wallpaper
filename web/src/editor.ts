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
  type Place,
  pick,
  pickColor,
  type Spec,
  top,
} from './core/color';
import { type Curve, needs } from './core/curve';
import { random } from './core/palettes';
import { moved, type PhotoPlace, pinched, type Size, WHOLE } from './core/place';
import { KINDS, type Kind, lampAt, SIZE_MAX, SIZE_MIN, type Texture } from './core/texture';
import { BLENDS, BLUR_MAX, type Blend, type Wash } from './core/wash';
import type { Photo } from './drawing';
import { whole } from './slider';

export type Stop = 'top' | 'middle' | 'bottom';
export type Type = 'solid' | 'auto' | 'custom';
/** What is on the colors, each added and taken off by itself. */
export type Effect = 'photo' | 'texture' | 'curve' | 'highlight';

const same = (a: Oklch, b: Oklch) => a.l === b.l && a.c === b.c && a.h === b.h;
const START_TEXTURE: Texture = { kind: 'damask', depth: 0.6, size: 1 };
const START_CURVE: Curve = { axis: 'vertical', amount: 0.5 };
const fresh = (): Wash => ({ blend: 'duotone', amount: 1, saturation: 1 });

/** An automatic gradient as one of chosen colors, its ends and its middle; any other as it is. */
const chosen = (spec: Spec): Spec =>
  isAuto(spec)
    ? { ...spec, first: top(spec), second: bottom(spec), mid: spec.first, bias: 0.5 }
    : spec;

interface Off {
  photo?: {
    photo: Photo;
    place: PhotoPlace;
    wash: Wash;
    strengths: Partial<Record<Blend, number>>;
  };
  texture?: Texture;
  curve?: Curve;
  highlight?: { reflect: number; light?: Place };
}

export class Editor {
  /** The colors and texture alone; the wash is beside them. */
  spec: Spec;
  stop: Stop = 'top';
  /** The color as the field holds it, kept beside the color so black and the grays remember their hue. */
  pick: Pick;
  photo?: Photo;
  wash = fresh();
  /** What part of the photo shows. */
  photoPlace = WHOLE;
  /** The saturation last touched along the field's bottom, where every one is black. */
  private touched?: number;
  /** The colors Custom had when it was left, and the color it left in their place: Custom brings them back while that one is unchanged. */
  private left?: { spec: Spec; color: Oklch };
  private strengths: Partial<Record<Blend, number>> = {};
  /** What each effect was when it was turned off, for when it is turned on again. */
  private off: Off = {};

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
        Object.assign(spec, chosen(from));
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
    this.spec = { ...this.spec, bias: whole(clamp(bias, BIAS_MIN, BIAS_MAX)) };
  }

  removeMiddle() {
    this.spec = { ...this.spec, mid: undefined, bias: 0.5 };
    this.choose('bottom');
  }

  /** Turns the gradient over. Auto's becomes three chosen colors, since its own run from light to dark. */
  swap() {
    const from = this.spec;
    if (!from.gradient) return;
    this.spec = {
      ...chosen(from),
      first: bottom(from),
      second: top(from),
      bias: 1 - from.bias,
    };
    this.choose(this.stop);
  }

  /** Puts another palette in the colors' place, over the same texture or photo. */
  randomize() {
    this.spec = random(this.spec, this.has('photo') && this.wash.blend === 'duotone');
    this.choose('top');
  }

  get texture(): Texture | undefined {
    return this.spec.texture;
  }

  has(effect: Effect): boolean {
    if (effect === 'photo') return Boolean(this.photo);
    return this.spec[effect === 'highlight' ? 'reflect' : effect] !== undefined;
  }

  /** Light shows on a slope, and a flat sheet has none. */
  get lights(): boolean {
    return Boolean(this.spec.texture || this.spec.curve);
  }

  /** Adds an effect as it last was. A photo is added only if one was turned off; `load` takes one chosen. */
  add(effect: Effect) {
    if (this.has(effect)) return;
    if (effect === 'photo') this.restorePhoto();
    if (effect === 'texture') this.addTexture();
    if (effect === 'curve') this.spec = { ...this.spec, curve: this.off.curve ?? START_CURVE };
    if (effect === 'highlight') this.addHighlight();
  }

  remove(effect: Effect) {
    if (!this.has(effect)) return;
    const { texture, curve, reflect, light } = this.spec;
    if (effect === 'photo' && this.photo) {
      const { photo, photoPlace: place, wash, strengths } = this;
      this.removePhoto();
      this.off.photo = { photo, place, wash, strengths };
    }
    if (effect === 'texture') {
      this.off.texture = texture;
      this.spec = { ...this.spec, texture: undefined };
    }
    if (effect === 'curve') {
      this.off.curve = curve;
      this.bend();
    }
    if (effect === 'highlight' && reflect !== undefined) {
      this.off.highlight = { reflect, light };
      this.highlight = undefined;
    }
  }

  private restorePhoto() {
    const { photo } = this.off;
    if (!photo) return;
    this.photo = photo.photo;
    this.photoPlace = photo.place;
    this.wash = photo.wash;
    this.strengths = photo.strengths;
  }

  /** Puts a texture on the colors, or over the photo: the last one there was. */
  addTexture() {
    this.spec = { ...this.spec, texture: this.off.texture ?? START_TEXTURE };
  }

  get size(): number {
    return this.spec.texture?.size ?? 1;
  }

  set size(size: number) {
    this.changeTexture({ size: whole(clamp(size, SIZE_MIN, SIZE_MAX)) });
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

  /** Bends the sheet from flat along `axis`, if it bends along the other. */
  turn(axis: 'vertical' | 'horizontal') {
    const { curve } = this.spec;
    if (curve?.axis === (axis === 'vertical' ? 'horizontal' : 'vertical')) {
      this.spec = { ...this.spec, curve: { axis, amount: 0 } };
    }
  }

  /** Lights the slopes as much as suits the texture: glass and metal shine more than cloth. */
  addHighlight() {
    const { texture } = this.spec;
    const { highlight } = this.off;
    if (highlight) {
      this.spec = { ...this.spec, ...highlight };
      return;
    }
    this.highlight = (texture && KINDS[texture.kind].shine) || 0.5;
  }

  /** The Highlight's strength, or none. Without one its light goes back to where the gradient puts it. */
  set highlight(reflect: number | undefined) {
    this.spec = { ...this.spec, reflect };
    if (reflect === undefined) delete this.spec.light;
  }

  /** Where the light is, 0 to 1 across and down. */
  get lamp(): Place {
    return this.spec.light ?? lampAt(this.spec);
  }

  set lamp([x, y]: Place) {
    this.spec = { ...this.spec, light: [clamp(x), clamp(y)] };
  }

  set curve(amount: number) {
    const { curve } = this.spec;
    if (curve)
      this.spec = { ...this.spec, curve: { ...curve, amount: whole(clamp(amount, -1, 1)) } };
  }

  set blend(next: Blend) {
    this.strengths[this.wash.blend] = this.wash.amount;
    this.wash = { ...this.wash, blend: next, amount: this.strengths[next] ?? BLENDS[next].amount };
  }

  set strength(amount: number) {
    this.wash = { ...this.wash, amount };
  }

  /** How much of its own blur the texture has over the photo. */
  get blur(): number {
    return this.wash.blur ?? 1;
  }

  set blur(blur: number) {
    this.wash = { ...this.wash, blur: whole(clamp(blur, 0, BLUR_MAX)) };
  }

  /** Puts a photo behind the texture, if there is one, in another photo's place: it starts as Duotone, whole, with the lighter color on top. */
  load(photo: Photo) {
    this.removePhoto();
    this.photo = photo;
    if (top(this.spec).l < bottom(this.spec).l) this.swap();
  }

  /** Puts a photo behind the colors as they are, washed as a link says. */
  show(photo: Photo, wash: Wash, place: PhotoPlace) {
    this.removePhoto();
    this.photo = photo;
    this.photoPlace = place;
    // No blend isn't offered, and one of no strength looks the same.
    this.wash = wash.blend === 'none' ? { ...wash, blend: 'tint', amount: 0 } : wash;
  }

  /** Moves the photo from `start` by a drag of `dx` and `dy` across a preview of `size`. */
  movePhoto(start: PhotoPlace, dx: number, dy: number, size: Size) {
    if (!this.photo) return;
    const { w, h } = this.photo;
    this.photoPlace = moved(start, dx, dy, [w, h], this.canvas(size));
  }

  /** Makes the photo `times` as large as at `start` and turns it `by` degrees, keeping what is at `at` on a preview of `size` there. */
  pinchPhoto(start: PhotoPlace, times: number, by: number, [x, y]: Size, size: Size) {
    if (!this.photo) return;
    const { w, h } = this.photo;
    const from: Size = [x - size[0] / 2, y - size[1] / 2];
    this.photoPlace = pinched(start, times, by, from, [w, h], this.canvas(size));
  }

  /** The photo's size where it is drawn in a preview: a bent one is larger, to reach the edges. */
  private canvas([w, h]: Size): Size {
    return needs(this.spec.curve, Math.max(w, 1), Math.max(h, 1));
  }

  /** Takes the photo away for good, and one turned off. */
  private removePhoto() {
    this.off.photo = undefined;
    this.photo = undefined;
    this.photoPlace = WHOLE;
    this.wash = fresh();
    this.strengths = {};
  }
}
