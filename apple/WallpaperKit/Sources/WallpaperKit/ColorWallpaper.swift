import Foundation

/// The wallpaper's color: one color, or two as a
/// raking gradient, chosen and mixed in OKLCH and drawn in Display P3. A
/// color P3 cannot show keeps its lightness and hue and loses chroma until
/// it fits.
///
/// A port of Android's `ColorWallpaper.kt`, which explains each choice. The
/// two draw the same picture from the same spec and seed, and keep a spec as
/// the same line; `android/wallpaper-core/src/test/resources/golden.json` holds both to it.
public enum ColorWallpaper {
    /// OKLCH: lightness 0 to 1, chroma 0 to about 0.37, hue in degrees.
    public struct Oklch: Equatable, Sendable {
        public var l: Double
        public var c: Double
        public var h: Double

        public init(_ l: Double, _ c: Double, _ h: Double) {
            self.l = l
            self.c = c
            self.h = h
        }
    }

    /// What is drawn: `first` alone, or with `gradient` a gradient from
    /// `first` at the top to `second` at the bottom. With no `second` the
    /// gradient is automatic: the piece of Euclid's ramp that `first` is the
    /// middle of (`Euclid.around`). A chosen `second` can have a `mid`
    /// color, which the gradient passes through `bias` of the way down. With
    /// a `wash` it is drawn over the kept photo, not in place of it. A
    /// `texture` is lit by the color or gradient, and a photo is seen through it.
    public struct Spec: Equatable, Sendable {
        public var first: Oklch
        public var gradient: Bool
        public var second: Oklch?
        public var wash: PhotoWash.Wash?
        public var mid: Oklch?
        public var bias: Double
        public var texture: WallpaperTexture.Texture?
        public var curve: WallpaperCurve.Curve?
        /// Highlight: how much the surface reflects the gradient as a room around it with two soft lights, 0 to 1.
        public var reflect: Double?
        /// Where the light was put, 0 to 1 across and down the picture; nil has the gradient place it. `write` leaves it out, since the web and Android have no such light: an app keeps it beside the line.
        public var light: SIMD2<Double>?

        public init(first: Oklch, gradient: Bool = false, second: Oklch? = nil, wash: PhotoWash.Wash? = nil, mid: Oklch? = nil, bias: Double = 0.5, texture: WallpaperTexture.Texture? = nil, curve: WallpaperCurve.Curve? = nil, reflect: Double? = nil) {
            self.first = first
            self.gradient = gradient
            self.second = second
            self.wash = wash
            self.mid = mid
            self.bias = bias
            self.texture = texture
            self.curve = curve
            self.reflect = reflect
        }

        /// Whether the gradient is Euclid's ramp around `first`.
        public var isAuto: Bool { gradient && second == nil }

        public var top: Oklch { isAuto ? Euclid.around(first)[0] : first }
        public var bottom: Oklch { second ?? Euclid.around(first).last! }

        /// An automatic gradient as one of chosen colors, its ends and its middle; any other as it is.
        public var chosen: Spec {
            guard isAuto else { return self }
            var spec = self
            (spec.first, spec.second, spec.mid, spec.bias) = (top, bottom, first, 0.5)
            return spec
        }

        /// The gradient turned over; one color as it is. An automatic one becomes chosen colors, since its own run from light to dark.
        public var swapped: Spec {
            guard gradient else { return self }
            var spec = chosen
            (spec.first, spec.second, spec.bias) = (bottom, top, 1 - spec.bias)
            return spec
        }

        /// With the lighter of its ends on top, so Recolor keeps a photo's light and dark.
        public var lightTop: Spec { gradient && top.l < bottom.l ? swapped : self }

        /// This one's colors on the texture, curve and lightboxes of `other`.
        public func surfaced(as other: Spec?) -> Spec {
            var spec = self
            (spec.texture, spec.curve, spec.reflect, spec.light) = (other?.texture, other?.curve, other?.reflect, other?.light)
            return spec
        }

        /// The middle color where it is drawn: only on a gradient with a chosen bottom.
        public var middle: Oklch? { gradient && second != nil ? mid : nil }
    }

    /// The least and most `Spec.bias`.
    public static let biasRange = 0.25...0.75

    /// Euclid's shading bend (arfct/quantum, `bend.shade`), a Fourier series in hue: a1, b1, a2, b2, …
    static let shadeBendSeries = [-5.107, -12.175, 10.051, -0.639, 2.868, 2.957, -1.424, -0.378]
    static let pivotL = 0.7045
    static let shadeEndL = 0.2631
    static let bendEase = 1.5

    /// The width of each channel's noise, in 8-bit steps.
    static let noise = 4.0

    /// The first wallpaper's color.
    public static let firstColor = parse("#1e1e1e")!

    /// Chartreuse, whose hue Euclid holds as it darkens, and its neighbors yellow and lime, by where the bend is whole again.
    static let heldHue = 120.0
    static let heldFrom = 98.32
    static let heldTo = 130.85

    /// The degrees Euclid's shading turns a ramp of hue `h` by its 950.
    static func shadeBend(_ h: Double) -> Double {
        let th = radians(h)
        var sum = 0.0
        for n in 1...shadeBendSeries.count / 2 {
            sum += shadeBendSeries[2 * n - 2] * cos(Double(n) * th) + shadeBendSeries[2 * n - 1] * sin(Double(n) * th)
        }
        let hue = turn(h)
        let share = hue < heldHue ? (heldHue - hue) / (heldHue - heldFrom) : (hue - heldHue) / (heldTo - heldHue)
        return sum * min(share, 1)
    }

    /// A shade of `color`, darker by `by`, its hue bent as
    /// Euclid bends a ramp when shading it, and as vivid there as `color` is.
    public static func darker(_ color: Oklch, by: Double) -> Oklch {
        let l = max(color.l - by, 0)
        let position = clamp((color.l - l) / (pivotL - shadeEndL))
        return Pick(l: l, vivid: vivid(color), h: turn(color.h + shadeBend(color.h) * pow(position, bendEase))).color
    }

    /// A color as the picker holds it: lightness, hue, and the share 0 to 1
    /// of the most chroma Display P3 holds there.
    public struct Pick: Equatable, Sendable {
        public var l: Double
        public var vivid: Double
        public var h: Double

        public init(l: Double, vivid: Double, h: Double) {
            self.l = l
            self.vivid = vivid
            self.h = h
        }

        public var color: Oklch { Oklch(l, vivid * ColorWallpaper.maxChroma(l, h), h) }
    }

    /// The share of the most chroma P3 holds at `color`'s lightness and hue that it has.
    static func vivid(_ color: Oklch) -> Double {
        let most = maxChroma(color.l, color.h)
        return most > 1e-6 ? clamp(color.c / most) : 0
    }

    /// `color` as the picker holds it. A gray has no hue of its own and takes `hue`.
    public static func pick(_ color: Oklch, hue: Double) -> Pick {
        let vivid = vivid(color)
        return Pick(l: clamp(color.l), vivid: vivid, h: vivid < 0.004 ? hue : color.h)
    }

    /// A lightness and a chroma that P3 holds at every hue.
    private static let stripL = 0.76
    private static let stripC = 0.125

    /// The colors the picker's strip of hues is drawn in, from hue 0 round to
    /// 360: each `vivid` of the way from one lightness and chroma for all of
    /// them, 0, to its purest, 1. Close together, since the purest turn sharply
    /// at P3's primaries.
    public static func hues(_ vivid: Double) -> [Oklch] {
        (0...180).map { i in
            let h = Double(i) * 2
            let cusp = cusp(h)
            return Oklch(stripL + (cusp.l - stripL) * vivid, stripC + (cusp.c - stripC) * vivid, h)
        }
    }

    // MARK: The picker's field

    /// Where a color is on the picker's field: saturation and value, each 0 to 1.
    public struct Hsv: Equatable, Sendable {
        public var s: Double
        public var v: Double

        public init(s: Double, v: Double) {
            self.s = s
            self.v = v
        }
    }

    /// The picker's field for hue `h`, as Display P3 pixels like `render`'s:
    /// saturation from 0 at the left to 1 at the right, value from 1 at the
    /// top to 0 at the bottom.
    public static func field(hue h: Double, columns: Int, rows: Int) -> [UInt8] {
        var out = [UInt8]()
        out.reserveCapacity(columns * rows * 4)
        let cusp = cusp(h)
        for y in 0..<rows {
            let v = 1 - Double(y) / Double(rows - 1)
            for x in 0..<columns {
                let c = p3(okhsv(h, Double(x) / Double(columns - 1), v, cusp: cusp))
                for k in 0..<3 { out.append(UInt8((c[k] * 255).rounded())) }
                out.append(255)
            }
        }
        return out
    }

    /// Okhsv (Björn Ottosson, 2021) over Display P3.
    public static func okhsv(_ h: Double, _ s: Double, _ v: Double) -> Oklch {
        okhsv(h, s, v, cusp: cusp(h))
    }

    static func okhsv(_ h: Double, _ s: Double, _ v: Double, cusp: (l: Double, c: Double)) -> Oklch {
        if v <= 0 { return Oklch(0, 0, h) }
        let sMax = cusp.c / cusp.l
        let tMax = cusp.c / (1 - cusp.l)
        let k = 1 - hsvS0 / sMax
        let d = hsvS0 + tMax - tMax * k * s
        let lv = 1 - s * hsvS0 / d
        let cv = s * tMax * hsvS0 / d
        var l = v * lv
        var c = v * cv
        let lvt = toeInverse(lv)
        let cvt = cv * lvt / lv
        let lt = toeInverse(l)
        c *= lt / l
        l = lt
        let scale = hsvScale(lvt, cvt, h)
        return Oklch(clamp(l * scale), c * scale, h)
    }

    /// Where `color` is on the field for its hue, or for `hue` when it is a gray.
    public static func hsv(_ color: Oklch, hue: Double) -> Hsv {
        if color.l <= 1e-9 { return Hsv(s: 0, v: 0) }
        let h = color.c < 1e-6 ? hue : color.h
        let cusp = cusp(h)
        let sMax = cusp.c / cusp.l
        let tMax = cusp.c / (1 - cusp.l)
        let k = 1 - hsvS0 / sMax
        let t = tMax / (color.c + color.l * tMax)
        let lv = t * color.l
        let cv = t * color.c
        let lvt = toeInverse(lv)
        let cvt = cv * lvt / lv
        let l = color.l / hsvScale(lvt, cvt, h)
        let v = toe(l) / lv
        let s = (hsvS0 + tMax) * cv / (tMax * hsvS0 + tMax * k * cv)
        return Hsv(s: clamp(s), v: clamp(v))
    }

    /// The lightness and chroma of the hue's purest P3 color, by bisection.
    static func cusp(_ h: Double) -> (l: Double, c: Double) {
        func inside(_ s: Double) -> Bool { linearP3(Oklch(1, s, h)).min() >= 0 }
        var low = 0.0
        var high = 0.05
        while inside(high) && high < 4 {
            low = high
            high += 0.05
        }
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if inside(mid) { low = mid } else { high = mid }
        }
        let l = cbrt(1 / linearP3(Oklch(1, low, h)).max())
        return (l, l * low)
    }

    private static let hsvS0 = 0.5
    private static let toeK1 = 0.206
    private static let toeK2 = 0.03
    private static let toeK3 = (1 + toeK1) / (1 + toeK2)

    private static func toe(_ x: Double) -> Double {
        let a = toeK3 * x - toeK1
        return 0.5 * (a + (a * a + 4 * toeK2 * toeK3 * x).squareRoot())
    }

    private static func toeInverse(_ x: Double) -> Double { (x * x + toeK1 * x) / (toeK3 * (x + toeK2)) }

    private static func hsvScale(_ lvt: Double, _ cvt: Double, _ h: Double) -> Double {
        let top = linearP3(Oklch(lvt, cvt, h)).max()
        return top > 1e-9 ? cbrt(1 / top) : 1
    }

    /// The most chroma Display P3 holds at lightness `l` and hue `h`.
    static func maxChroma(_ l: Double, _ h: Double) -> Double { fit(Oklch(l, 0.5, h)).c }

    // MARK: Color spaces

    private static let srgbToXYZ = Matrix(
        0.4123907993, 0.3575843394, 0.1804807884,
        0.2126390059, 0.7151686788, 0.0721923954,
        0.0193308187, 0.1191947798, 0.9505321522)
    private static let p3ToXYZ = Matrix(
        0.4865709486, 0.2656676932, 0.1982172852,
        0.2289745641, 0.6917385218, 0.0792869141,
        0.0, 0.0451133819, 1.0439443689)
    private static let srgbToLMS = Matrix(
        0.4122214708, 0.5363325363, 0.0514459929,
        0.2119034982, 0.6806995451, 0.1073969566,
        0.0883024619, 0.2817188376, 0.6299787005)
    private static let lmsToLab = Matrix(
        0.2104542553, 0.7936177850, -0.0040720468,
        1.9779984951, -2.4285922050, 0.4505937099,
        0.0259040371, 0.7827717662, -0.8086757660)
    private static let p3ToLMS = srgbToLMS.times(srgbToXYZ.inverse).times(p3ToXYZ)
    private static let lmsToP3 = p3ToLMS.inverse
    private static let labToLMS = lmsToLab.inverse

    /// sRGB's curve, which Display P3 shares: a channel 0 to 1 to linear light.
    static func decode(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    static func encode(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }

    /// Linear Display P3 for `color`, unclamped.
    static func linearP3(_ color: Oklch) -> SIMD3<Double> {
        let lms = labToLMS.apply(SIMD3(color.l, color.c * cos(radians(color.h)), color.c * sin(radians(color.h))))
        return lmsToP3.apply(lms * lms * lms)
    }

    /// `color` as Display P3's three channels, 0 to 1 on its curve, fitted first.
    public static func p3(_ color: Oklch) -> SIMD3<Double> {
        let lin = linearP3(fit(color))
        return SIMD3(encode(clamp(lin.x)), encode(clamp(lin.y)), encode(clamp(lin.z)))
    }

    /// The color of sRGB's channels, 0 to 1 on its curve.
    static func fromSRGB(_ r: Double, _ g: Double, _ b: Double) -> Oklch {
        let lms = srgbToLMS.apply(SIMD3(decode(r), decode(g), decode(b)))
        let lab = lmsToLab.apply(SIMD3(cbrt(lms.x), cbrt(lms.y), cbrt(lms.z)))
        let c = hypot(lab.y, lab.z)
        return c < 1e-7 ? Oklch(lab.x, 0, 0) : Oklch(lab.x, c, turn(degrees(atan2(lab.z, lab.y))))
    }

    /// `#rrggbb` read as sRGB; nil when it isn't one.
    public static func parse(_ hex: String) -> Oklch? {
        var digits = hex.trimmingCharacters(in: .whitespaces)
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let v = Int(digits, radix: 16) else { return nil }
        return fromSRGB(Double(v >> 16 & 0xFF) / 255, Double(v >> 8 & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    /// Whether P3 shows `color` as it is.
    static func inGamut(_ color: Oklch) -> Bool {
        let lin = linearP3(color)
        return lin.min() >= -1e-6 && lin.max() <= 1 + 1e-6
    }

    /// `color`, with less chroma where P3 cannot show it, at the same lightness and hue.
    static func fit(_ color: Oklch) -> Oklch {
        let start = Oklch(clamp(color.l), max(color.c, 0), color.h)
        if inGamut(start) { return start }
        var low = 0.0
        var high = start.c
        for _ in 0..<24 {
            let mid = (low + high) / 2
            if inGamut(Oklch(start.l, mid, start.h)) { low = mid } else { high = mid }
        }
        return Oklch(start.l, low, start.h)
    }

    /// The color `t` of the way from `a` to `b`, the short way round the hue. A gray takes the other's hue.
    static func mix(_ a: Oklch, _ b: Oklch, _ t: Double) -> Oklch {
        let ha = a.c < 1e-4 ? b.h : a.h
        let hb = b.c < 1e-4 ? a.h : b.h
        var dh = (hb - ha).truncatingRemainder(dividingBy: 360)
        if dh > 180 { dh -= 360 } else if dh < -180 { dh += 360 }
        return Oklch(a.l + (b.l - a.l) * t, a.c + (b.c - a.c) * t, turn(ha + dh * t))
    }

    /// How far along the color curve the gradient is `t` of the way down, for
    /// a middle color `bias` of the way down: monotone, and a straight line at 0.5.
    static func ease(_ t: Double, _ bias: Double) -> Double {
        let b = min(max(bias, biasRange.lowerBound), biasRange.upperBound)
        let s1 = 0.5 / b
        let s2 = 0.5 / (1 - b)
        let m = 2 / (1 / s1 + 1 / s2)
        let (x0, w, y0, m0, m1) = t <= b ? (0, b, 0, s1, m) : (b, 1 - b, 0.5, m, s2)
        let x = clamp((t - x0) / w)
        let x2 = x * x
        let x3 = x2 * x
        let start = y0 * (2 * x3 - 3 * x2 + 1) + w * m0 * (x3 - 2 * x2 + x)
        let end = (y0 + 0.5) * (-2 * x3 + 3 * x2) + w * m1 * (x3 - x2)
        return clamp(start + end)
    }

    /// The gradient's color `t` of the way down, in gamut.
    public static func color(_ spec: Spec, at t: Double) -> Oklch {
        if !spec.gradient { return fit(spec.first) }
        if spec.isAuto {
            let around = Euclid.around(spec.first)
            let at = clamp(t) * Double(around.count - 1)
            let i = min(Int(at), around.count - 2)
            return fit(mix(around[i], around[i + 1], at - Double(i)))
        }
        let top = fit(spec.first)
        let bottom = fit(spec.bottom)
        guard let mid = spec.middle.map(fit) else { return mix(top, bottom, t) }
        let u = ease(t, spec.bias)
        func lab(_ c: Oklch) -> SIMD3<Double> { SIMD3(c.l, c.c * cos(radians(c.h)), c.c * sin(radians(c.h))) }
        let a = lab(top)
        let b = lab(bottom)
        let handle = 2 * lab(mid) - (a + b) / 2
        let start = (1 - u) * (1 - u) * a
        let v = start + 2 * u * (1 - u) * handle + u * u * b
        let c = (v.y * v.y + v.z * v.z).squareRoot()
        return fit(Oklch(clamp(v.x), c, c < 1e-6 ? mid.h : turn(degrees(atan2(v.z, v.y)))))
    }

    // MARK: Drawing

    /// Steps of the gradient computed in OKLCH; between them it is linear in P3's channels.
    static let steps = 1024

    /// The gradient's `steps` + 1 colors from top to bottom, as P3's channels from 0 to 1.
    static func ramp(_ spec: Spec) -> [SIMD3<Float>] {
        (0...steps).map { SIMD3<Float>(p3(color(spec, at: Double($0) / Double(steps)))) }
    }

    /// How far each column's line of one color sags below the middle's: the
    /// lower arc of a circle twice the picture's width across.
    static func sags(width w: Int) -> [Double] {
        let r = 2 * Double(w)
        return (0..<w).map { x in
            let dx = Double(x) + 0.5 - Double(w) / 2
            return r - max(r * r - dx * dx, 0).squareRoot()
        }
    }

    /// The pixels to a point taken for a picture of a screen no one has described: a phone's 400 points across, or a display's 720 down.
    public static func unit(width w: Int, height h: Int) -> Double { w > h ? Double(h) / 720 : Double(w) / 400 }

    /// Row `y`'s places down the gradient, with nothing over it.
    @inline(__always)
    static func plain(_ y: Int, _ sags: [Double], height h: Int, _ row: UnsafeMutablePointer<WallpaperTexture.Look>) {
        let fromBottom = Double(h) - (Double(y) + 0.5)
        for x in 0..<sags.count { row[x] = .init(t: clamp(1 - (fromBottom - sags[x]) / Double(h))) }
    }

    /// The picture as Display P3 pixels: red, green, blue and 255. `seed`
    /// fixes the noise. `unit` is the picture's pixels to a point of the
    /// screen it is a picture of, which sizes a texture.
    public static func render(_ spec: Spec, width w: Int, height h: Int, seed: Int64 = 1, unit: Double? = nil) -> [UInt8] {
        guard w > 0, h > 0 else { return [] }
        let painter = WallpaperTexture.Painter(spec, width: w, height: h, unit: unit ?? self.unit(width: w, height: h))
        let count = w * h * 4
        if !spec.gradient && painter == nil {
            let c = p3(spec.first) * 255
            let pixel = [UInt8(c.x.rounded()), UInt8(c.y.rounded()), UInt8(c.z.rounded()), 255]
            return [UInt8](unsafeUninitializedCapacity: count) { out, made in
                for i in 0..<count { out[i] = pixel[i & 3] }
                made = count
            }
        }
        let colors = WallpaperTexture.Colors(spec, slopes: painter != nil)
        let sags = sags(width: w)
        let band = 64
        return [UInt8](unsafeUninitializedCapacity: count) { out, made in
            withUnsafeTemporaryAllocation(of: WallpaperTexture.Look.self, capacity: w * band) { looks in
                nonisolated(unsafe) let looks = looks.baseAddress!
                var noise = Noise(seed: seed)
                var p = out.baseAddress!
                // The noise is one run of numbers down the picture, so only the looks are shared out by row.
                let stop = WallpaperStop.current
                for top in stride(from: 0, to: h, by: band) {
                    if stop?.isStopped == true {
                        p.initialize(repeating: 0, count: (h - top) * w * 4)
                        break
                    }
                    let rows = min(band, h - top)
                    DispatchQueue.concurrentPerform(iterations: rows) { i in
                        plain(top + i, sags, height: h, looks + i * w)
                        painter?.look(top + i, looks + i * w)
                    }
                    for i in 0..<rows * w {
                        let v = colors.color(looks[i])
                        p[0] = noise.dither(v.x)
                        p[1] = noise.dither(v.y)
                        p[2] = noise.dither(v.z)
                        p[3] = 255
                        p += 4
                    }
                }
            }
            made = count
        }
    }

    /// xorshift64: a fresh number for each channel, so the noise is a different color at every pixel.
    struct Noise {
        private var state: UInt64

        init(seed: Int64) {
            state = UInt64(bitPattern: seed) ^ 0x5DEECE66D
            if state == 0 { state = 1 }
        }

        /// `v`, on 0 to 255, with its noise, rounded.
        @inline(__always)
        mutating func dither(_ v: Float) -> UInt8 {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            let n = (Float(state >> 40) / 16_777_216 - 0.5) * Float(ColorWallpaper.noise)
            return UInt8(min(max(Int(v + n + 0.5), 0), 255))
        }
    }

    // MARK: Keeping

    /// The spec as one line, the one Android keeps: `solid` or `gradient`,
    /// the colors as L C H, then `mid` with its L C H and bias, then
    /// `texture` with its key, depth and size, `curve` with its axis and amount,
    /// `reflect` with its amount, then `wash` with its blend, amount, and saturation where it is not 1,
    /// and after that the photo's blur where that is not 1.
    public static func write(_ spec: Spec) -> String {
        var parts = [spec.gradient ? "gradient" : "solid", lch(spec.first)]
        if let second = spec.second {
            parts.append(lch(second))
            if let mid = spec.mid { parts += ["mid", lch(mid), decimals(spec.bias, 3)] }
        }
        if let texture = spec.texture { parts += ["texture", texture.kind.rawValue, decimals(texture.depth, 3), decimals(texture.size, 3)] }
        if let curve = spec.curve { parts += ["curve", curve.axis.rawValue, decimals(curve.amount, 3)] }
        if let reflect = spec.reflect, reflect > 0 { parts += ["reflect", decimals(reflect, 3)] }
        if let wash = spec.wash {
            parts += ["wash", wash.blend.rawValue, decimals(wash.amount, 3)]
            if wash.saturation != 1 || wash.blur != 1 { parts.append(decimals(wash.saturation, 3)) }
            if wash.blur != 1 { parts.append(decimals(wash.blur, 3)) }
        }
        return parts.joined(separator: " ")
    }

    /// The spec a line keeps; nil when it isn't one. A texture this version doesn't know is left out, and its colors kept.
    public static func read(_ text: String) -> Spec? {
        let all = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let washAt = all.firstIndex(of: "wash")
        let colored = all[..<(washAt ?? all.endIndex)]
        let reflectAt = colored.firstIndex(of: "reflect")
        let bent = colored[..<(reflectAt ?? colored.endIndex)]
        let curveAt = bent.firstIndex(of: "curve")
        let surfaced = bent[..<(curveAt ?? bent.endIndex)]
        let textureAt = surfaced.firstIndex(of: "texture")
        let before = surfaced[..<(textureAt ?? surfaced.endIndex)]
        let midAt = before.firstIndex(of: "mid")
        let parts = before[..<(midAt ?? before.endIndex)]
        guard let kind = parts.first, kind == "gradient" || kind == "solid" else { return nil }
        guard let numbers = doubles(parts.dropFirst()), numbers.count == 3 || numbers.count == 6 else { return nil }
        var spec = Spec(first: Oklch(numbers[0], numbers[1], numbers[2]), gradient: kind == "gradient")
        if numbers.count == 6 { spec.second = Oklch(numbers[3], numbers[4], numbers[5]) }
        if let textureAt {
            let parts = surfaced[(textureAt + 1)...]
            guard parts.count == 3, let key = parts.first, let values = doubles(parts.dropFirst()) else { return nil }
            let size = min(max(values[1], WallpaperTexture.sizeRange.lowerBound), WallpaperTexture.sizeRange.upperBound)
            spec.texture = WallpaperTexture.Kind(rawValue: key).map { .init($0, depth: clamp(values[0]), size: size) }
        }
        if let curveAt {
            let parts = bent[(curveAt + 1)...]
            guard parts.count == 2, let axis = parts.first.flatMap(WallpaperCurve.Axis.init), let values = doubles(parts.dropFirst()) else { return nil }
            spec.curve = .init(axis, amount: min(max(values[0], -1), 1))
        }
        if let reflectAt {
            guard let values = doubles(colored[(reflectAt + 1)...]), values.count == 1 else { return nil }
            spec.reflect = clamp(values[0])
        }
        if let midAt {
            guard let mid = doubles(before[(midAt + 1)...]), mid.count == 4 else { return nil }
            spec.mid = Oklch(mid[0], mid[1], mid[2])
            spec.bias = min(max(mid[3], biasRange.lowerBound), biasRange.upperBound)
        }
        if let washAt {
            guard washAt + 1 < all.count, let blend = PhotoWash.Blend(rawValue: all[washAt + 1]), let values = doubles(all[(washAt + 2)...]) else { return nil }
            spec.wash = PhotoWash.Wash(
                blend, amount: values.first.map { clamp($0) } ?? blend.amount,
                saturation: values.count > 1 ? min(max(values[1], 0), PhotoWash.saturationMax) : 1,
                blur: values.count > 2 ? min(max(values[2], PhotoWash.blurRange.lowerBound), PhotoWash.blurRange.upperBound) : 1)
        }
        return spec
    }

    private static func doubles(_ parts: ArraySlice<String>) -> [Double]? {
        let numbers = parts.compactMap(Double.init).filter(\.isFinite)
        return numbers.count == parts.count ? numbers : nil
    }

    private static func decimals(_ value: Double, _ places: Int) -> String {
        String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func lch(_ c: Oklch) -> String { "\(decimals(c.l, 5)) \(decimals(c.c, 5)) \(decimals(c.h, 3))" }

    // MARK: Arithmetic

    @inline(__always)
    static func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
    static func radians(_ degrees: Double) -> Double { degrees / 180 * .pi }
    static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    /// `h` brought to 0 up to 360.
    static func turn(_ h: Double) -> Double {
        (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }

    /// A 3 by 3 matrix, row by row.
    private struct Matrix: Sendable {
        let m: [Double]

        init(_ m: Double...) { self.m = m }
        init(_ m: [Double]) { self.m = m }

        func apply(_ v: SIMD3<Double>) -> SIMD3<Double> {
            let x = m[0] * v.x + m[1] * v.y + m[2] * v.z
            let y = m[3] * v.x + m[4] * v.y + m[5] * v.z
            let z = m[6] * v.x + m[7] * v.y + m[8] * v.z
            return SIMD3(x, y, z)
        }

        func times(_ b: Matrix) -> Matrix {
            Matrix((0..<9).map { i in
                let row = i / 3 * 3
                let col = i % 3
                let near = m[row] * b.m[col] + m[row + 1] * b.m[3 + col]
                return near + m[row + 2] * b.m[6 + col]
            })
        }

        var inverse: Matrix {
            let (a, b, c) = (m[0], m[1], m[2])
            let (d, e, f) = (m[3], m[4], m[5])
            let (g, h, i) = (m[6], m[7], m[8])
            let det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
            let cofactors: [Double] = [
                e * i - f * h, c * h - b * i, b * f - c * e,
                f * g - d * i, a * i - c * g, c * d - a * f,
                d * h - e * g, b * g - a * h, a * e - b * d,
            ]
            return Matrix(cofactors.map { $0 / det })
        }
    }
}
