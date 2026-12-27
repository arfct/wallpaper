import WallpaperKit
import AppKit

/// A tile in System Settings' Wallpaper pane: a preset, or the custom colors the app also edits.
enum PaneTile: Equatable {
    case custom
    case preset(Preset)

    struct Preset: Equatable {
        let id: String
        let name: String
        let color: String
        var spec: ColorWallpaper.Spec { .init(first: ColorWallpaper.parse(color) ?? ColorWallpaper.firstColor, gradient: true) }
    }

    /// The colors of Android's `ColorWallpaper.SWATCHES`, each the middle of its automatic gradient.
    static let presets = [
        Preset(id: "ink", name: "Ink", color: "#1e1e1e"),
        Preset(id: "paper", name: "Paper", color: "#eeeeee"),
        Preset(id: "clay", name: "Clay", color: "#928a82"),
        Preset(id: "ocean", name: "Ocean", color: "#005493"),
        Preset(id: "fern", name: "Fern", color: "#33815c"),
        Preset(id: "berry", name: "Berry", color: "#941751"),
    ]
    static let all = [custom] + presets.map(preset)

    /// Version 0.1's only tile was "quicksilver", so a desktop that has it keeps its colors.
    var id: String {
        switch self {
        case .custom: "quicksilver"
        case .preset(let p): "preset." + p.id
        }
    }

    var name: String {
        switch self {
        case .custom: "Custom"
        case .preset(let p): p.name
        }
    }

    init(configuration: Data?) {
        let id = configuration.map { String(decoding: $0, as: UTF8.self) }
        self = Self.all.first { $0.id == id } ?? .custom
    }

    /// What the tile draws with the pane's `values`.
    func kept(_ values: PaneValues) -> WallpaperStore.Kept {
        switch self {
        case .custom:
            return WallpaperStore.load()
        case .preset(let p):
            var kept = WallpaperStore.Kept()
            kept.spec = p.spec
            if let motion = values.motion { kept.motion = motion }
            if let seconds = values.seconds { kept.seconds = seconds }
            return kept
        }
    }

    /// The rows of the pane's settings box.
    func options(_ kept: WallpaperStore.Kept) -> [WallpaperOption] {
        let motion = WallpaperOption.picker(.init(id: "motion", localizedLabel: "Motion", defaultValueID: kept.motion.rawValue,
            items: WallpaperStore.Motion.allCases.map { .item(.init(id: $0.rawValue, localizedName: $0.label, isDownloaded: true)) }))
        let times = Set([10, 30, 60, 120, 180, Int(kept.seconds.rounded())]).sorted()
        let duration = WallpaperOption.picker(.init(id: "duration", localizedLabel: "Duration", defaultValueID: String(Int(kept.seconds.rounded())),
            items: times.map { .item(.init(id: String($0), localizedName: Self.time($0), isDownloaded: true)) }))
        guard self == .custom else { return [motion, duration] }
        let wells = PaneValues.Well.allCases.map { WallpaperOption.color(.init(id: $0.rawValue, localizedLabel: $0.label, defaultColor: .init($0.color(in: kept.spec)))) }
        return [.group(.init(id: "colors", localizedLabel: "Colors", options: wells)), motion, duration]
    }

    private static func time(_ seconds: Int) -> String {
        if seconds % 60 != 0 { return "\(seconds) seconds" }
        return seconds == 60 ? "1 minute" : "\(seconds / 60) minutes"
    }
}

/// The pane's choices for one wallpaper, by option ID.
struct PaneValues: Codable, Equatable {
    enum Well: String, CaseIterable {
        case top, middle, bottom

        var label: String { rawValue.capitalized }

        func color(in spec: ColorWallpaper.Spec) -> ColorWallpaper.Oklch {
            // An automatic gradient's three are its ends and its middle.
            let spec = spec.chosen
            return switch self {
            case .top: spec.first
            case .middle: spec.middle ?? ColorWallpaper.color(spec, at: spec.bias)
            case .bottom: spec.gradient ? spec.bottom : spec.first
            }
        }
    }

    enum Kind: Codable, Equatable {
        struct Picker: Codable, Equatable { var id: String }
        struct Color: Codable, Equatable { var color: PaneColor }
        struct Toggle: Codable, Equatable { var isOn: Bool }
        case picker(Picker)
        case color(Color)
        case toggle(Toggle)
    }

    var values: [String: Kind] = [:]

    var motion: WallpaperStore.Motion? {
        if case .picker(let p)? = values["motion"] { WallpaperStore.Motion(rawValue: p.id) } else { nil }
    }

    var seconds: Double? {
        if case .picker(let p)? = values["duration"] { Double(p.id) } else { nil }
    }

    func color(_ well: Well) -> ColorWallpaper.Oklch? {
        if case .color(let c)? = values[well.rawValue] { c.color.oklch } else { nil }
    }

    /// Reads a creation request's `descriptor`, whose types are private, through their own Codable.
    static func read(_ descriptor: Any?) -> (tile: PaneTile, values: PaneValues) {
        guard let descriptor else { return (.custom, .init()) }
        let parts = Mirror(reflecting: descriptor).children
        let tile = PaneTile(configuration: parts.first { $0.label == "configuration" }?.value as? Data)
        guard var raw = parts.first(where: { $0.label == "optionValues" })?.value else { return (tile, .init()) }
        let optional = Mirror(reflecting: raw)
        if optional.displayStyle == .optional {
            guard let some = optional.children.first?.value else { return (tile, .init()) }
            raw = some
        }
        do {
            guard let codable = raw as? any Encodable else { throw CocoaError(.coderInvalidValue) }
            return (tile, try JSONDecoder().decode(PaneValues.self, from: JSONEncoder().encode(codable)))
        } catch {
            debugLog("option values unread: \(error)")
            return (tile, .init())
        }
    }

    /// Saves what the pane changed since it last spoke, so the pane and the
    /// app each win when used last. Returns whether anything was saved.
    func saveCustom() -> Bool {
        guard !values.isEmpty, let file = WallpaperStore.folder?.appendingPathComponent("pane.json") else { return false }
        let seen = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PaneValues.self, from: $0) } ?? .init()
        guard seen != self else { return false }
        var kept = WallpaperStore.load()
        var changed = false
        func new(_ id: String) -> Bool { values[id] != seen.values[id] }
        if new("motion"), let motion, motion != kept.motion { kept.motion = motion; changed = true }
        if new("duration"), let seconds, Int(seconds) != Int(kept.seconds.rounded()) { kept.seconds = seconds; changed = true }
        // Compared with the colors as they were, since each well's default comes from the others.
        let before = kept.spec
        for well in Well.allCases where new(well.rawValue) {
            guard let color = color(well), !PaneColor(color).near(PaneColor(well.color(in: before))) else { continue }
            changed = true
            kept.spec = kept.spec.chosen
            switch well {
            case .top: kept.spec.first = color
            case .middle:
                if kept.spec.second == nil { kept.spec.second = before.gradient ? before.bottom : before.first }
                kept.spec.gradient = true
                kept.spec.mid = color
            case .bottom:
                kept.spec.gradient = true
                kept.spec.second = color
            }
        }
        do {
            if changed { try WallpaperStore.save(kept, photoChanged: false) }
            try JSONEncoder().encode(self).write(to: file, options: .atomic)
        } catch { debugLog("pane values not saved: \(error)") }
        return changed
    }
}

/// `WallpaperTypes.WallpaperColor` as it is coded: the components and a property list of the color space.
struct PaneColor: Codable, Equatable {
    var components: [Double]
    var colorSpace: Data

    private static let p3 = CGColorSpace(name: CGColorSpace.displayP3)!

    init(_ color: ColorWallpaper.Oklch) {
        let c = ColorWallpaper.p3(color)
        components = [c.x, c.y, c.z, 1]
        colorSpace = Self.p3.copyPropertyList().flatMap { try? PropertyListSerialization.data(fromPropertyList: $0, format: .binary, options: 0) } ?? Data()
    }

    /// Display P3, 0 to 1.
    private var rgb: [Double]? {
        guard let list = try? PropertyListSerialization.propertyList(from: colorSpace, format: nil),
              let space = CGColorSpace(propertyListPlist: list as CFPropertyList),
              let color = CGColor(colorSpace: space, components: components.map { CGFloat($0) })?.converted(to: Self.p3, intent: .defaultIntent, options: nil),
              let c = color.components, c.count >= 3 else { return nil }
        return c.prefix(3).map { min(max(Double($0), 0), 1) }
    }

    func near(_ other: PaneColor) -> Bool {
        guard let a = rgb, let b = other.rgb else { return false }
        return zip(a, b).allSatisfy { abs($0 - $1) < 0.004 }
    }

    var oklch: ColorWallpaper.Oklch? {
        guard let rgb else { return nil }
        let v = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        let x = 0.4865709486 * v[0] + 0.2656676932 * v[1] + 0.1982172852 * v[2]
        let y = 0.2289745641 * v[0] + 0.6917385218 * v[1] + 0.0792869141 * v[2]
        let z = 0.0451133819 * v[1] + 1.0439443689 * v[2]
        let l = cbrt(0.8189330101 * x + 0.3618667424 * y - 0.1288597137 * z)
        let m = cbrt(0.0329845436 * x + 0.9293118715 * y + 0.0361456387 * z)
        let s = cbrt(0.0482003018 * x + 0.2643662691 * y + 0.6338517070 * z)
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let h = atan2(b, a) * 180 / .pi
        return .init(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, hypot(a, b), h < 0 ? h + 360 : h)
    }
}
