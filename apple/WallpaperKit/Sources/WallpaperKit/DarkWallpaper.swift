/// The colors a wallpaper has in Dark Mode when none were chosen for it. Only
/// the Mac's changes with the appearance, so Android has no copy of this.
extension ColorWallpaper {
    /// Dark Mode's lightness for a color of lightness `l`: a line, so a
    /// gradient keeps its order, that leaves Ink about where it is.
    static func darkL(_ l: Double) -> Double { min(l, 0.15 + 0.26 * l) }

    /// `color` for Dark Mode: its hue bent as Euclid shades it, and no more chroma than it had.
    static func dark(_ color: Oklch) -> Oklch {
        var dark = darker(color, by: color.l - darkL(color.l))
        dark.c = min(dark.c, color.c)
        return dark
    }
}

extension ColorWallpaper.Spec {
    /// The same wallpaper for Dark Mode: each chosen color darkened, and the rest as it is.
    public var dark: Self {
        var spec = self
        spec.first = ColorWallpaper.dark(first)
        spec.second = second.map(ColorWallpaper.dark)
        spec.mid = mid.map(ColorWallpaper.dark)
        return spec
    }
}
