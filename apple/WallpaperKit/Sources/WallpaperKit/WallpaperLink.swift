import Foundation

/// A wallpaper as a wallpaper.fyi link: its `spec`, and the address of its `image`, if it has one, with the part of it at `place`.
/// The `spec` has a wash where there is an image. A port of `web/src/core/link.ts`; the README lists the parameters, and `web/test/links.json` holds the two together.
public struct WallpaperLink: Equatable, Sendable {
    /// What part of the image shows: the place on it at the middle of the picture, and how many times larger it is than it need be to cover.
    public struct Place: Equatable, Sendable {
        public var x, y, zoom: Double

        public init(x: Double = 0.5, y: Double = 0.5, zoom: Double = 1) { (self.x, self.y, self.zoom) = (x, y, zoom) }
    }

    public var spec: ColorWallpaper.Spec
    public var image: String?
    public var place: Place

    public init(spec: ColorWallpaper.Spec, image: String? = nil, place: Place = Place()) {
        (self.spec, self.image, self.place) = (spec, image, place)
    }

    public static let site = "https://wallpaper.fyi/edit"
    private static let imageMax = 2048
    /// What a texture and a bend are where the link doesn't say. Links leave these out, so they can't change.
    private static let depth = 0.6
    private static let bend = 0.5
    /// The colors of an image that came without any, for when some are laid over it.
    private static let plain = [ColorWallpaper.Oklch(0.8, 0.155, 62), .init(0.66, 0.235, 12), .init(0.4, 0.135, 300)]

    /// The link, which the site and the apps open.
    public var url: URL { URL(string: "\(Self.site)?\(parameters)")! }

    var parameters: String {
        var parts: [String] = []
        func add(_ key: String, _ value: String, usual: String? = nil) { if value != usual { parts.append("\(key)=\(value)") } }
        if !spec.gradient { add("type", "solid") }
        let colors = if spec.gradient, let second = spec.second { [spec.first, spec.mid, second].compactMap { $0 } } else { [spec.first] }
        add("colors", colors.map { [Self.short($0.l, 4), Self.short($0.c, 4), Self.short(($0.h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360), 1)].joined(separator: "-") }.joined(separator: ","))
        if colors.count == 3 { add("middle", Self.short(spec.bias), usual: "0.5") }
        if let texture = spec.texture {
            add("texture", texture.kind.rawValue)
            add("depth", Self.short(texture.depth), usual: Self.short(Self.depth))
            add("size", Self.short(texture.size), usual: "1")
        }
        if let curve = spec.curve {
            add("bend", Self.short(curve.amount))
            add("axis", curve.axis.rawValue, usual: "vertical")
        }
        if let reflect = spec.reflect { add("lighting", Self.short(reflect)) }
        if let light = spec.light { add("light", "\(Self.short(light.x)),\(Self.short(light.y))") }
        if let image {
            let wash = spec.wash ?? .init(.none)
            add("image", image.addingPercentEncoding(withAllowedCharacters: Self.unescaped) ?? "")
            add("blend", Self.name(wash.blend), usual: "recolor")
            add("strength", Self.short(wash.amount), usual: Self.short(wash.blend.amount))
            add("saturation", Self.short(wash.saturation), usual: "1")
            add("blur", Self.short(wash.blur), usual: "1")
            add("position", "\(Self.short(place.x)),\(Self.short(place.y))", usual: "0.5,0.5")
            add("zoom", Self.short(place.zoom), usual: "1")
        }
        return parts.joined(separator: "&")
    }

    /// The wallpaper in `address`, or nil: after its ?, or after the # of an older link, which goes first. The oldest have the line the apps keep there.
    public init?(_ address: String) {
        let halves = address.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let old = halves.count > 1 ? halves[1] : ""
        let query = halves[0].firstIndex(of: "?").map { String(halves[0][halves[0].index(after: $0)...]) } ?? ""
        // Some apps send a link on with all of that part escaped.
        func either(_ text: String) -> WallpaperLink? { Self.read(text) ?? Self.read(text.removingPercentEncoding ?? "") }
        guard let link = either(old) ?? Self.readOld(old.removingPercentEncoding ?? "") ?? either(query) else { return nil }
        self = link
    }

    /// `text`, if it is an image's address on the web.
    public static func imageAddress(_ text: String?) -> String? {
        guard let text, text.utf16.count <= imageMax, text.wholeMatch(of: #/(?i)https://[^/?#@\s]+([/?#]\S*)?/#) != nil, URL(string: text)?.host() != nil else { return nil }
        return text
    }

    private static let unescaped = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~:/")

    private static func name(_ blend: PhotoWash.Blend) -> String { blend.label.lowercased().replacing(" ", with: "-") }

    /// `v` to so many places, without the zeros at its end.
    private static func short(_ v: Double, _ places: Int = 3) -> String {
        var text = String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), v)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text == "-0" ? "0" : text
    }

    private static func number(_ text: String?) -> Double? {
        guard let text, text.wholeMatch(of: #/-?([0-9]+\.?[0-9]*|\.[0-9]+)/#) != nil else { return nil }
        return Double(text)
    }

    private static func numbers(_ text: String?, separator: Character) -> [Double]? {
        guard let text else { return nil }
        let all = text.split(separator: separator, omittingEmptySubsequences: false).map { number(String($0)) }
        return all.contains(nil) ? nil : all.compactMap { $0 }
    }

    private static func point(_ text: String?) -> SIMD2<Double>? {
        guard let at = numbers(text, separator: ","), at.count == 2 else { return nil }
        return SIMD2(at[0], at[1]).clamped(lowerBound: SIMD2(), upperBound: SIMD2(repeating: 1))
    }

    /// L-C-H, or six hex digits as the web writes sRGB.
    private static func color(_ text: String) -> ColorWallpaper.Oklch? {
        if text.wholeMatch(of: #/[0-9a-fA-F]{6}/#) != nil { return ColorWallpaper.parse(text) }
        guard let n = numbers(text, separator: "-"), n.count == 3 else { return nil }
        return .init(min(max(n[0], 0), 1), min(max(n[1], 0), 0.5), n[2].truncatingRemainder(dividingBy: 360))
    }

    private static func colors(_ text: String?) -> [ColorWallpaper.Oklch]? {
        guard let all = text?.split(separator: ",", omittingEmptySubsequences: false).map({ color(String($0)) }), all.count <= 3, !all.contains(nil) else { return nil }
        return all.compactMap { $0 }
    }

    /// Nil without colors or an image. Any other value that can't be read is as if it weren't there.
    private static func read(_ query: String) -> WallpaperLink? {
        var all: [String: String] = [:]
        for part in query.split(separator: "&") {
            guard let at = part.firstIndex(of: "="), at > part.startIndex, all[String(part[..<at])] == nil,
                  let value = String(part[part.index(after: at)...]).removingPercentEncoding, !value.isEmpty else { continue }
            all[String(part[..<at])] = value
        }
        func amount(_ key: String, _ usual: Double, _ range: ClosedRange<Double> = 0...1) -> Double {
            min(max(number(all[key]) ?? usual, range.lowerBound), range.upperBound)
        }

        let image = imageAddress(all["image"])
        let given = colors(all["colors"])
        guard given != nil || image != nil else { return nil }
        let colors = given ?? plain
        var spec = ColorWallpaper.Spec(first: colors[0], gradient: all["type"] != "solid")
        if spec.gradient, colors.count > 1 { spec.second = colors.last }
        if spec.gradient, colors.count == 3 { (spec.mid, spec.bias) = (colors[1], amount("middle", 0.5, ColorWallpaper.biasRange)) }
        if let kind = all["texture"].flatMap(WallpaperTexture.Kind.init) {
            spec.texture = .init(kind, depth: amount("depth", depth), size: amount("size", 1, WallpaperTexture.sizeRange))
        }
        let axis = all["axis"].flatMap(WallpaperCurve.Axis.init)
        if axis != nil || number(all["bend"]) != nil { spec.curve = .init(axis ?? .vertical, amount: amount("bend", bend, -1...1)) }
        if number(all["lighting"]) != nil { spec.reflect = amount("lighting", 0) }
        spec.light = point(all["light"])
        guard let image else { return WallpaperLink(spec: spec) }

        let blend = PhotoWash.Blend.allCases.first { name($0) == all["blend"] } ?? (given == nil ? .none : .duotone)
        spec.wash = .init(blend, amount: amount("strength", blend.amount), saturation: amount("saturation", 1, 0...PhotoWash.saturationMax), blur: amount("blur", 1, PhotoWash.blurRange))
        let at = point(all["position"]) ?? SIMD2(0.5, 0.5)
        return WallpaperLink(spec: spec, image: image, place: Place(x: at.x, y: at.y, zoom: amount("zoom", 1, 1...3)))
    }

    private static func readOld(_ text: String) -> WallpaperLink? {
        let parts = text.split(separator: "&", omittingEmptySubsequences: false)
        guard let line = parts.first, var spec = ColorWallpaper.read(String(line).replacing("_", with: " ")) else { return nil }
        spec.wash = nil
        spec.light = point(parts.dropFirst().first { $0.hasPrefix("light=") }.map { String($0.dropFirst(6)) })
        return WallpaperLink(spec: spec)
    }
}
