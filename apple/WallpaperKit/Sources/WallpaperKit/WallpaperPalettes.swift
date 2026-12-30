import Foundation

/// Sanzo Wada's palettes, from arfct/sanzo-wada-colors, for the editor's
/// Random Colors. The file has all 581; a gradient holds two or three
/// colors, so only the palettes of two or three are offered.
public enum WallpaperPalettes {
    /// Each palette offered, its colors in the book's order.
    static let all: [[ColorWallpaper.Oklch]] = {
        guard let file = Bundle.module.url(forResource: "sanzo-wada", withExtension: "json", subdirectory: "Palettes"),
              let data = try? Data(contentsOf: file),
              let palettes = try? JSONDecoder().decode([String: [String]].self, from: data) else { fatalError("no palettes") }
        return palettes.values.filter { (2...3).contains($0.count) }.map { $0.map { ColorWallpaper.parse($0)! } }
    }()

    /// `spec` in `palette`'s colors from top to bottom, with the texture and wash it has.
    static func apply(_ palette: [ColorWallpaper.Oklch], to spec: ColorWallpaper.Spec) -> ColorWallpaper.Spec {
        var next = spec
        next.gradient = true
        (next.first, next.second, next.mid, next.bias) = (palette[0], palette.last, palette.count == 3 ? palette[1] : nil, 0.5)
        return next
    }

    /// `palette` with the lighter of its ends on top, so Recolor keeps a photo's light and dark.
    static func lit(_ palette: [ColorWallpaper.Oklch]) -> [ColorWallpaper.Oklch] {
        palette[0].l < palette[palette.count - 1].l ? palette.reversed() : palette
    }

    /// `spec` in the colors of a palette other than the one it has, for Recolor with the lighter end on top.
    public static func random(_ spec: ColorWallpaper.Spec, recolor: Bool = false) -> ColorWallpaper.Spec {
        all.map { apply(recolor ? lit($0) : $0, to: spec) }
            .filter { $0.first != spec.first || $0.second != spec.second || $0.mid != spec.mid }
            .randomElement()!
    }
}
