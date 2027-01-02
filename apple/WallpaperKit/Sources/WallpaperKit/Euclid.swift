import Foundation

/// Euclid's ramps (arfct/quantum, `palette/euclid-palette.json`) for any
/// color: the piece of a ramp an automatic gradient draws.
///
/// A port of that part of Android's `Euclid.kt`, which explains the numbers
/// and holds them to Euclid's published steps.
enum Euclid {
    /// The lightness of the gray at each step, from the 50 to the 950.
    private static let ladder = [
        0.982, 0.9543, 0.926, 0.8971, 0.8673, 0.8368, 0.8053, 0.7728, 0.7393, 0.7045,
        0.6683, 0.6305, 0.5909, 0.549, 0.5044, 0.4566, 0.4044, 0.3486, 0.2631,
    ]

    private struct Family {
        let hue, light, dark, shade: Double

        init(_ hue: Double, _ light: Double, _ dark: Double, _ shade: Double = 1) {
            self.hue = hue
            self.light = light
            self.dark = dark
            self.shade = shade
        }
    }

    /// Rose, red, orange, amber, yellow, chartreuse, lime, green, emerald,
    /// teal, cyan, sky, blue, cobalt, indigo, iris, violet, purple, fuchsia and pink.
    private static let families = [
        Family(16.44, 0.842, 0.933),
        Family(29.53, 0.829 * 0.9593, 0.883 * 0.9593),
        Family(47.6, 0.904, 0.956),
        Family(77.81, 0.962 * 0.8838, 0.976 * 0.8838, 1.3),
        Family(98.32, 0.98, 0.96),
        Family(120, 0.942, 1.135),
        Family(130.85, 0.889, 0.931),
        Family(143.58, 0.71, 0.78, 1.3),
        Family(162.48, 0.707, 0.836, 1.3),
        Family(182.5, 0.753, 0.822, 1.3),
        Family(210.22, 0.92, 0.832, 1.3),
        Family(233.02, 0.979 * 0.8475, 0.869 * 0.8475),
        Family(246, 1.009, 0.916),
        Family(259.82, 0.997, 0.851),
        Family(268, 1.002, 0.896),
        Family(281.02, 1.009, 0.922),
        Family(292.72, 0.994, 0.985),
        Family(303.9, 1.015, 0.991),
        Family(322.15, 0.976, 0.961),
        Family(354.31, 0.734, 0.898),
    ]

    private static func family(_ hue: Double) -> Family {
        let next = families.first { $0.hue > hue } ?? families[0]
        let prev = families.last { $0.hue <= hue } ?? families[families.count - 1]
        let u = ColorWallpaper.turn(hue - prev.hue) / ColorWallpaper.turn(next.hue - prev.hue)
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * u }
        return Family(hue, mix(prev.light, next.light), mix(prev.dark, next.dark), mix(prev.shade, next.shade))
    }

    /// How far a gray of lightness `l` is down from the 500, 1 at the 950 and 0 from the 500 up.
    private static func shade(_ l: Double) -> Double {
        ColorWallpaper.clamp((ColorWallpaper.pivotL - l) / (ColorWallpaper.pivotL - ladder[ladder.count - 1]))
    }

    /// Tints keep the 500's hue.
    private static func bend(_ hue: Double, _ l: Double) -> Double {
        ColorWallpaper.shadeBend(hue) * pow(shade(l), ColorWallpaper.bendEase)
    }

    /// The hue at its 500 of the ramp that has hue `h` at a gray of lightness `l`: `bend` undone.
    private static func unbend(_ h: Double, _ l: Double) -> Double {
        var low = h - 40
        var high = h + 40
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if mid + bend(mid, l) < h { low = mid } else { high = mid }
        }
        return ColorWallpaper.turn((low + high) / 2)
    }

    private static func bell(_ l: Double) -> Double {
        let last = Double(ladder.count - 1)
        var i = last
        if let below = ladder.firstIndex(where: { $0 <= l }) {
            i = below == 0 ? 0 : Double(below) - (l - ladder[below]) / (ladder[below - 1] - ladder[below])
        }
        let t = i / last
        return 0.8264 + 0.6673 * t - 0.6412 * t * t
    }

    private static func share(_ family: Family, _ l: Double) -> Double {
        let shade = shade(l)
        return bell(l) * (family.light + (family.dark - family.light) * shade) * (1 + (family.shade - 1) * shade)
    }

    private static func cap(_ l: Double) -> Double { 0.915 * pow(max(1 - l, 0), 0.871) }

    private static func luminance(_ color: ColorWallpaper.Oklch) -> Double {
        let p3 = ColorWallpaper.linearP3(color)
        return 0.2289745641 * p3.x + 0.6917385218 * p3.y + 0.0792869141 * p3.z
    }

    /// How far `around` reaches each way, in the lightness of the gray as luminous.
    static let reach = 0.15
    private static let side = 16

    /// The piece of a ramp that `color` is the middle of, lightest first.
    static func around(_ color: ColorWallpaper.Oklch) -> [ColorWallpaper.Oklch] { last.ramp(color) }

    /// The last ramp made, since a picture asks for it at each step down the gradient.
    private final class Last: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: (color: ColorWallpaper.Oklch, ramp: [ColorWallpaper.Oklch])?

        func ramp(_ color: ColorWallpaper.Oklch) -> [ColorWallpaper.Oklch] {
            lock.withLock {
                if let kept, kept.color == color { return kept.ramp }
                let ramp = Euclid.make(color)
                kept = (color, ramp)
                return ramp
            }
        }
    }

    private static let last = Last()

    private static func make(_ color: ColorWallpaper.Oklch) -> [ColorWallpaper.Oklch] {
        let middle = ColorWallpaper.fit(color)
        let gray = cbrt(ColorWallpaper.clamp(luminance(middle)))
        let hue = unbend(middle.h, gray)
        let family = family(hue)
        func chroma(_ g: Double, _ l: Double, _ h: Double) -> Double { min(share(family, g) * ColorWallpaper.maxChroma(l, h), cap(l)) }
        let own = chroma(gray, middle.l, middle.h)
        let scale = own > 1e-6 ? middle.c / own : 0
        func at(_ g: Double) -> ColorWallpaper.Oklch {
            let h = ColorWallpaper.turn(hue + bend(hue, g))
            func made(_ l: Double) -> ColorWallpaper.Oklch { .init(l, min(scale * chroma(g, l, h), ColorWallpaper.maxChroma(l, h)), h) }
            let target = g * g * g
            var low = 0.0
            var high = 1.0
            for _ in 0..<24 {
                let mid = (low + high) / 2
                if luminance(made(mid)) < target { low = mid } else { high = mid }
            }
            return made((low + high) / 2)
        }
        let top = min(gray + reach, 1)
        let bottom = max(gray - reach, 0)
        return (0...2 * side).map { i in
            let u = Double(i) / Double(side)
            if i == side { return middle }
            return i < side ? at(top + (gray - top) * u) : at(gray + (bottom - gray) * (u - 1))
        }
    }
}
