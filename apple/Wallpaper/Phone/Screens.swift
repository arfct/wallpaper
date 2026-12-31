#if !APPCLIP
import SharedWallpaper
#endif
import SwiftUI
import UIKit

/// One of the device's screens, upright.
struct Screen: Equatable {
    let name: String
    let points: CGSize
    let radii: RectangleCornerRadii
    /// The panel's own, upright. Nil until the app has been on it.
    var pixels: CGSize?

    var area: CGFloat { points.width * points.height }

    var onItsSide: CGSize { CGSize(width: points.height, height: points.width) }

    /// Its size held as a window of `size` is.
    func held(as size: CGSize) -> CGSize { size.width > size.height ? onItsSide : points }
}

/// The screens of a device with more than one. The system describes only the
/// one the app is on, so each is read when the app is on it, and kept.
enum Screens {
    /// What a screen is taken to be until the app has been on it, by model.
    private static let unread: [String: [Screen]] = [
        // iPhone Duo.
        "iPhone19,4": [
            Screen(name: outer, points: CGSize(width: 466, height: 678), radii: .init(topLeading: 8, bottomLeading: 8, bottomTrailing: 59, topTrailing: 59)),
            Screen(name: inner, points: CGSize(width: 669, height: 951), radii: .init(topLeading: 55, bottomLeading: 55, bottomTrailing: 55, topTrailing: 55)),
        ],
    ]
    private static let outer = "Outer Screen", inner = "Inner Screen"
    /// By model, because a backup can be restored to another one.
    private static var key: String { "screens " + model }

    /// Smallest first. Empty for a device with one screen.
    static var all: [Screen] {
        var found = read.compactMap { screen($1, pixels: $0) }
        if found.count < 2 {
            var rest = unread[model] ?? []
            // The one read takes the place of the one nearest its size.
            if let one = found.first, let near = rest.indices.min(by: { abs(rest[$0].area - one.area) < abs(rest[$1].area - one.area) }) { rest.remove(at: near) }
            found += rest
        }
        guard found.count > 1 else { return [] }
        found.sort { $0.area < $1.area }
        return found.enumerated().map { Screen(name: $0 == found.count - 1 ? inner : outer, points: $1.points, radii: $1.radii, pixels: $1.pixels) }
    }

    /// The points and corners of each screen read, by its pixels, which Display Zoom doesn't change.
    private static var read: [String: [Double]] { UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]] ?? [:] }

    /// `pixels` is the name a screen is kept by: its pixels, as `1206x2622`.
    private static func screen(_ kept: [Double], pixels id: String) -> Screen? {
        let pixels = id.split(separator: "x").compactMap { Double($0) }
        guard kept.count == 6, pixels.count == 2 else { return nil }
        return Screen(name: "", points: CGSize(width: kept[0], height: kept[1]), radii: .init(topLeading: kept[2], bottomLeading: kept[3], bottomTrailing: kept[4], topTrailing: kept[5]), pixels: CGSize(width: pixels[0], height: pixels[1]))
    }

    /// Keeps what the system says of the screen a window fills.
    @MainActor static func keep(_ display: Display, on screen: UIScreen) {
        #if !APPCLIP
        now = Now(display, on: screen)
        #endif
        guard UIDevice.current.userInterfaceIdiom == .phone, display.size == screen.bounds.size else { return }
        let (size, native) = (display.size, screen.nativeBounds.size)
        let id = "\(Int(min(native.width, native.height)))x\(Int(max(native.width, native.height)))"
        var r = display.radii
        if size.width > size.height {
            // Its corners are turned with it, so those read upright stand.
            let most = max(r.topLeading, r.bottomLeading, r.bottomTrailing, r.topTrailing)
            r = read[id].flatMap { self.screen($0, pixels: id) }?.radii ?? current(size)?.radii ?? .init(topLeading: most, bottomLeading: most, bottomTrailing: most, topTrailing: most)
        }
        let next = [min(size.width, size.height), max(size.width, size.height), r.topLeading, r.bottomLeading, r.bottomTrailing, r.topTrailing].map(Double.init)
        guard read[id] != next else { return }
        UserDefaults.standard.set(read.merging([id: next]) { $1 }, forKey: key)
    }

    private static let model: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()

    #if !APPCLIP
    /// The screen the app was last on, which a shortcut's run of the app in the background can't ask for.
    private struct Now: Codable {
        let screen: SharedWallpaper.Screen
        let scale: Double
        let landscape: Bool

        @MainActor init(_ display: Display, on screen: UIScreen) {
            let (size, native) = (screen.bounds.size, screen.nativeBounds.size)
            // A window smaller than the screen has corners of its own.
            let whole = display.size == size
            let most = max(display.radii.topLeading, display.radii.bottomLeading, display.radii.bottomTrailing, display.radii.topTrailing)
            self.screen = .init(width: min(size.width, size.height), height: max(size.width, size.height),
                                pixelWidth: Int(min(native.width, native.height)), pixelHeight: Int(max(native.width, native.height)),
                                corners: whole ? Array(repeating: Double(most), count: 4) : nil)
            scale = screen.scale
            landscape = size.width > size.height
        }
    }

    private static let nowKey = "screen now"
    private static var now: Now? {
        get { UserDefaults.standard.data(forKey: nowKey).flatMap { try? JSONDecoder().decode(Now.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: nowKey) }
    }

    /// What our other apps are told of a picture of `size` pixels set now. Nil until the app has been on a screen.
    static func shared(_ size: CGSize) -> SharedWallpaper? {
        guard let now else { return nil }
        func told(_ screen: Screen) -> SharedWallpaper.Screen {
            let r = screen.radii
            return .init(width: screen.points.width, height: screen.points.height, pixelWidth: screen.pixels.map { Int($0.width) }, pixelHeight: screen.pixels.map { Int($0.height) },
                         corners: [r.topLeading, r.bottomLeading, r.bottomTrailing, r.topTrailing].map(Double.init))
        }
        let both = all.map(told)
        let at = both.firstIndex { $0.pixelWidth == now.screen.pixelWidth && $0.pixelHeight == now.screen.pixelHeight }
        return SharedWallpaper(width: Int(size.width), height: Int(size.height), scale: now.scale, screens: at == nil ? [now.screen] : both, screen: at ?? 0, landscape: now.landscape)
    }
    #endif

    /// The one a window of `size` is on.
    static func current(_ size: CGSize) -> Screen? {
        all.first { $0.held(as: size) == size }
    }

    /// The one a window on `size` is not on.
    static func other(_ size: CGSize) -> Screen? {
        guard let current = current(size) else { return nil }
        return all.first { $0 != current }
    }

    /// The size of the largest screen on its side, which is how a fold is held open. The wallpaper is drawn for it, and the others show the middle of that, as iOS cuts it.
    /// A device with one screen has `size`.
    static func largest(_ size: CGSize) -> CGSize {
        guard current(size) != nil, let most = all.last else { return size }
        return most.onItsSide
    }

    /// The shape a small preview has: the largest screen on its side, and another upright unless a window of `size` is on it and isn't.
    static func previewed(_ other: Screen?, in size: CGSize) -> CGSize {
        guard let screen = other ?? current(size) else { return size }
        return screen == all.last ? screen.onItsSide : other == nil ? size : screen.points
    }

    /// The size of the wallpaper where it covers `shown`, all or part of a window of `size`.
    static func picture(covering shown: CGSize, in size: CGSize) -> CGSize {
        let whole = largest(size)
        guard whole.width > 0, whole.height > 0 else { return shown }
        let scale = max(shown.width / whole.width, shown.height / whole.height)
        return CGSize(width: whole.width * scale, height: whole.height * scale)
    }
}
