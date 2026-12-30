import Foundation

/// The wallpaper's wash: the color or
/// gradient of `ColorWallpaper` laid over a photo by one of `Blend`'s ways,
/// by `Wash.amount` of the way from the photo to the blend.
///
/// A port of Android's `PhotoWash.kt`, which explains each choice. Pixels
/// are Display P3, four bytes each, and the photo is the screen's shape
/// already, so the gradient lies on it as it lies on the screen.
public enum PhotoWash {
    /// A way of laying the color over the photo. The raw value is the key a
    /// wallpaper is kept with; Tint's and Overlay's are older than their labels.
    public enum Blend: String, CaseIterable, Sendable {
        case none
        case tint
        case multiply
        case screen
        case photoSoftLight = "photo-soft-light"
        case overlay
        case softLight = "soft-light"
        case color
        case duotone

        /// The blends offered, in the menu's order. None and Soft overlay are read and not offered.
        public static let offered: [Blend] = [.duotone, .multiply, .screen, .photoSoftLight, .overlay, .color, .tint]

        /// Its name in the menu. The keys are older: `tint` is Fade, and `color` is Tint.
        public var label: String {
            switch self {
            case .none: "None"
            case .tint: "Fade"
            case .multiply: "Darken"
            case .screen: "Lighten"
            case .photoSoftLight: "Soft"
            case .overlay: "Bold"
            case .softLight: "Soft overlay"
            case .color: "Tint"
            case .duotone: "Recolor"
            }
        }

        /// The strength it starts at when chosen.
        public var amount: Double {
            switch self {
            case .none: 0
            case .tint: 0.5
            default: 1
            }
        }
    }

    public static let saturationMax = 2.0
    /// How much of its own blur a texture can have over the photo.
    public static let blurRange = 0.0...2.0

    /// How the color lies over the photo: `amount` from 0, the photo, to 1,
    /// the blend whole, and the `saturation` of the result, 1 as it is.
    /// `blur` is how much of its own blur a texture over the photo has.
    public struct Wash: Equatable, Sendable {
        public var blend: Blend
        public var amount: Double
        public var saturation: Double
        public var blur: Double

        public init(_ blend: Blend, amount: Double? = nil, saturation: Double = 1, blur: Double = 1) {
            self.blend = blend
            self.amount = amount ?? blend.amount
            self.saturation = saturation
            self.blur = blur
        }

        /// Whether it leaves the photo as it is.
        public var isBare: Bool { (blend == .none || amount <= 0) && saturation == 1 }
    }

    /// Duotone's darkest and lightest, for a color with no chosen second.
    static let shadowL = 0.14
    static let highlightL = 0.97

    /// The share of the photo's darkest and lightest pixels Duotone leaves out when it stretches its lightness.
    static let clip = 0.01

    typealias Stop = (at: Double, color: ColorWallpaper.Oklch)

    /// Duotone's ramp from the photo's darkest to its lightest: from the
    /// bottom color of a chosen pair to the top one, whichever is darker,
    /// through their middle color as far from each as on the gradient, or a
    /// monotone of one color.
    static func tones(_ spec: ColorWallpaper.Spec) -> [Stop] {
        let first = ColorWallpaper.fit(spec.first)
        if spec.gradient, let second = spec.second.map(ColorWallpaper.fit) {
            guard let mid = spec.middle.map(ColorWallpaper.fit) else { return [(0, second), (1, first)] }
            // The bias is from the top color, and this ramp is from the bottom one.
            return [(0, second), (1 - spec.bias, mid), (1, first)]
        }
        let shadow = ColorWallpaper.darker(first, by: max(first.l - shadowL, 0))
        let highlight = ColorWallpaper.Pick(l: highlightL, vivid: ColorWallpaper.vivid(first) * 0.5, h: first.h).color
        let at = min(max((first.l - shadowL) / (highlightL - shadowL), 0.02), 0.98)
        return [(0, shadow), (at, first), (1, highlight)]
    }

    static func along(_ stops: [Stop], _ t: Double) -> ColorWallpaper.Oklch {
        if t <= stops[0].at { return stops[0].color }
        for i in 1..<stops.count where t <= stops[i].at {
            let (a, b) = (stops[i - 1], stops[i])
            return ColorWallpaper.mix(a.color, b.color, b.at > a.at ? (t - a.at) / (b.at - a.at) : 1)
        }
        return stops[stops.count - 1].color
    }

    private static let linear: [Float] = (0..<256).map { Float(ColorWallpaper.decode(Double($0) / 255)) }

    /// Display P3's luminance from its channels.
    private static let luminance = SIMD3<Float>(0.2289746, 0.6917385, 0.0792869)

    @inline(__always)
    private static func luma(_ v: SIMD3<Float>) -> Float {
        luminance.x * v.x + luminance.y * v.y + luminance.z * v.z
    }

    /// Lightness levels and places down the gradient in Color's table.
    private static let levels = 64
    private static let places = 256

    /// `photo` washed as `spec.wash` says; the photo as it is without one. `seed` fixes the noise.
    public static func apply(_ photo: [UInt8], width w: Int, height h: Int, spec: ColorWallpaper.Spec, seed: Int64 = 1) -> [UInt8] {
        precondition(photo.count == w * h * 4)
        guard let wash = spec.wash, !wash.isBare else { return photo }
        let blend = wash.blend
        let amount: Float = blend == .none ? 0 : Float(ColorWallpaper.clamp(wash.amount))
        let saturation = Float(min(max(wash.saturation, 0), saturationMax))
        let steps = ColorWallpaper.steps
        let sags = ColorWallpaper.sags(width: w)
        let linear = linear
        @inline(__always)
        func lightness(_ p: Int) -> Float {
            cbrtf(luma(SIMD3(linear[Int(photo[p])], linear[Int(photo[p + 1])], linear[Int(photo[p + 2])])))
        }

        // What the blend looks up: the gradient down the screen; for Color the
        // gradient's hue and vividness at each place and lightness; for
        // Duotone the tones, over the photo's lightness between its own ends.
        var table: [SIMD3<Float>] = []
        var low: Float = 0
        var span: Float = 1
        switch blend {
        case .none:
            break
        case .color:
            table.reserveCapacity(places * (levels + 1))
            for place in 0..<places {
                let g = ColorWallpaper.color(spec, at: Double(place) / Double(places - 1))
                let vivid = ColorWallpaper.vivid(g)
                for l in 0...levels {
                    table.append(SIMD3<Float>(ColorWallpaper.p3(ColorWallpaper.Pick(l: Double(l) / Double(levels), vivid: vivid, h: g.h).color)))
                }
            }
        case .duotone:
            var counts = [Int](repeating: 0, count: 256)
            for p in stride(from: 0, to: photo.count, by: 4) { counts[min(max(Int((lightness(p) * 255).rounded()), 0), 255)] += 1 }
            let cut = Int(Double(w * h) * clip)
            var sum = 0
            var lo = 0
            while lo < 255 && sum + counts[lo] <= cut { sum += counts[lo]; lo += 1 }
            sum = 0
            var hi = 255
            while hi > 0 && sum + counts[hi] <= cut { sum += counts[hi]; hi -= 1 }
            if hi > lo {
                low = Float(lo) / 255
                span = Float(hi - lo) / 255
            }
            let stops = tones(spec)
            table = (0...steps).map { SIMD3<Float>(ColorWallpaper.p3(along(stops, Double($0) / Double(steps)))) }
        default:
            table = ColorWallpaper.ramp(spec)
        }

        var random = ColorWallpaper.Noise(seed: seed)
        return [UInt8](unsafeUninitializedCapacity: w * h * 4) { out, count in
            var p = 0
            let stop = WallpaperStop.current
            for y in 0..<h {
                if y & 63 == 0, stop?.isStopped == true {
                    (out.baseAddress! + p).initialize(repeating: 0, count: (h - y) * w * 4)
                    break
                }
                let fromBottom = Double(h) - (Double(y) + 0.5)
                for x in 0..<w {
                    let px = SIMD3<Float>(Float(photo[p]), Float(photo[p + 1]), Float(photo[p + 2])) / 255
                    let t = ColorWallpaper.clamp(1 - (fromBottom - sags[x]) / Double(h))
                    var over = px
                    switch blend {
                    case .none:
                        break
                    case .color:
                        let l = lightness(p) * Float(levels)
                        let i = min(Int(l), levels - 1)
                        let base = Int((t * Double(places - 1)).rounded()) * (levels + 1) + i
                        over = table[base] + (table[base + 1] - table[base]) * (l - Float(i))
                    case .duotone:
                        let l = min(max((lightness(p) - low) / span, 0), 1) * Float(steps)
                        let i = min(Int(l), steps - 1)
                        over = table[i] + (table[i + 1] - table[i]) * (l - Float(i))
                    default:
                        let s = t * Double(steps)
                        let i = min(Int(s), steps - 1)
                        let g = table[i] + (table[i + 1] - table[i]) * Float(s - Double(i))
                        over = SIMD3(separable(blend, px.x, g.x), separable(blend, px.y, g.y), separable(blend, px.z, g.z))
                    }
                    var v = px + (over - px) * amount
                    if saturation != 1 {
                        let gray = SIMD3<Float>(repeating: luma(v))
                        v = gray + (v - gray) * saturation
                    }
                    out[p] = random.dither(v.x * 255)
                    out[p + 1] = random.dither(v.y * 255)
                    out[p + 2] = random.dither(v.z * 255)
                    out[p + 3] = 255
                    p += 4
                }
            }
            count = w * h * 4
        }
    }

    /// A separable blend of the photo's channel `b` and the color's `s`, as
    /// CSS Compositing defines it.
    @inline(__always)
    static func separable(_ blend: Blend, _ b: Float, _ s: Float) -> Float {
        switch blend {
        case .none: b
        case .multiply: b * s
        case .screen: b + s - b * s
        case .overlay: b <= 0.5 ? 2 * b * s : 1 - 2 * (1 - b) * (1 - s)
        case .softLight: softLight(b, s)
        case .photoSoftLight: softLight(s, b)
        case .tint, .color, .duotone: s
        }
    }

    /// CSS Compositing's soft light of source `s` over backdrop `b`.
    @inline(__always)
    private static func softLight(_ b: Float, _ s: Float) -> Float {
        if s <= 0.5 { return b - (1 - 2 * s) * b * (1 - b) }
        let d = b <= 0.25 ? ((16 * b - 12) * b + 4) * b : b.squareRoot()
        return b + (2 * s - 1) * (d - b)
    }
}
