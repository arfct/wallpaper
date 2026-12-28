import SwiftUI

/// One of the device's screens, upright.
struct Screen: Equatable {
    let name: String
    let points: CGSize
    let radii: RectangleCornerRadii

    /// Its size held as a window of `size` is.
    func held(as size: CGSize) -> CGSize { size.width > size.height ? CGSize(width: points.height, height: points.width) : points }
}

/// The screens of a device with more than one. The system tells an app only
/// of the one it is on, so these are listed by model.
enum Screens {
    private static let models: [String: [Screen]] = [
        // iPhone Duo. The inner one is drawn at these points and scaled to its panel.
        "iPhone19,4": [
            Screen(name: "Outer Screen", points: CGSize(width: 466, height: 678), radii: .init(topLeading: 8, bottomLeading: 8, bottomTrailing: 59, topTrailing: 59)),
            Screen(name: "Inner Screen", points: CGSize(width: 669, height: 951), radii: .init(topLeading: 55, bottomLeading: 55, bottomTrailing: 55, topTrailing: 55)),
        ],
    ]

    /// Empty for a device with one screen.
    static let all: [Screen] = models[model] ?? []

    private static let model: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()

    /// The one a window of `size` is on.
    static func current(_ size: CGSize) -> Screen? {
        all.first { $0.held(as: size) == size }
    }

    /// The one a window on `size` is not on.
    static func other(_ size: CGSize) -> Screen? {
        guard let current = current(size) else { return nil }
        return all.first { $0 != current }
    }

    /// The size of the largest screen, held as a window of `size` is. The wallpaper is drawn for it and the others show the middle of that, as iOS cuts it.
    static func largest(_ size: CGSize) -> CGSize {
        guard current(size) != nil, let most = all.max(by: { $0.points.width * $0.points.height < $1.points.width * $1.points.height }) else { return size }
        return most.held(as: size)
    }

    /// The size of the wallpaper where it covers `shown`, all or part of a window of `size`.
    static func picture(covering shown: CGSize, in size: CGSize) -> CGSize {
        let whole = largest(size)
        guard whole.width > 0, whole.height > 0 else { return shown }
        let scale = max(shown.width / whole.width, shown.height / whole.height)
        return CGSize(width: whole.width * scale, height: whole.height * scale)
    }
}
