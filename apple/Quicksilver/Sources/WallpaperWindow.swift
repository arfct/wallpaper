import AppKit
import AlchemyWallpaper
import SwiftUI
import UniformTypeIdentifiers

/// The window that edits Quicksilver Wallpaper, opened by its command.
@MainActor
enum WallpaperWindow {
    static let identifier = NSUserInterfaceItemIdentifier("Wallpaper")
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            window = make()
        }
        guard let window else { return }
        if !window.isVisible {
            let screen = NSScreen.main
            let shape = screen.map { $0.frame.width / $0.frame.height } ?? 1.6
            fill(window, model: WallpaperEditorModel(MacWallpaper.shared.kept()), shape: shape)
            window.center()
        }
        PanelController.activateForWindow()
        window.makeKeyAndOrderFront(nil)
    }

    static func make() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Quicksilver Wallpaper"
        window.identifier = identifier
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        return window
    }

    static func fill(_ window: NSWindow, model: WallpaperEditorModel, shape: CGFloat) {
        let editor = WallpaperEditor(model: model, shape: shape) { [weak window] in window?.close() }
            // The window follows the editor's height: a photo adds a row. It is resized on the next turn of the
            // main queue, never by constraints: those resize it inside AppKit's layout pass, where SwiftUI asking
            // for another update throws.
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                DispatchQueue.main.async { [weak window] in
                    if let window { resize(window, to: size) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        let host = NSHostingView(rootView: editor)
        let size = host.fittingSize
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(size)
    }

    /// Keeps the title bar where it is.
    private static func resize(_ window: NSWindow, to size: CGSize) {
        guard size.width > 0, size.height > 0, let now = window.contentView?.frame.size, now != size else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true)
    }
}

/// What the window has chosen so far. Nothing is kept until Set Wallpaper.
@MainActor @Observable
final class WallpaperEditorModel {
    enum Stop { case top, middle, bottom }

    enum Second: String, CaseIterable {
        case solid = "Solid", auto = "Auto", custom = "Custom"
    }

    /// The colors alone; the wash is beside them.
    private(set) var spec: ColorWallpaper.Spec
    private(set) var stop = Stop.top
    /// The color as the field holds it, kept beside the color so black and the grays remember their hue.
    private(set) var pick: ColorWallpaper.Pick
    private(set) var photo: Data?
    /// The photo at the most pixels the preview needs.
    private(set) var small: CGImage?
    private(set) var wash: PhotoWash.Wash
    var everySpace = MacWallpaper.shared.everySpace
    var isSetting = false
    var problem: String?
    /// The saturation last touched along the field's bottom, where every one is black.
    private var touched: Double?
    private var custom: ColorWallpaper.Oklch?
    private var strengths: [PhotoWash.Blend: Double] = [:]

    init(_ kept: MacWallpaper.Kept?) {
        var spec = kept?.spec ?? ColorWallpaper.Spec(first: ColorWallpaper.firstColor, gradient: true)
        let kept = (wash: spec.wash, photo: kept?.photo)
        spec.wash = nil
        self.spec = spec
        custom = spec.gradient ? spec.second : nil
        pick = ColorWallpaper.pick(spec.first, hue: spec.first.h)
        wash = kept.wash.flatMap { $0.blend == .none ? nil : $0 } ?? PhotoWash.Wash(.tint, amount: kept.photo == nil ? nil : 0, saturation: kept.wash?.saturation ?? 1)
        if let data = kept.photo { load(data) }
    }

    /// The colors with the wash, when there is a photo to wash. A bare photo keeps its wash: the line says there is a photo.
    var look: ColorWallpaper.Spec {
        var look = spec
        look.wash = photo == nil ? nil : wash
        return look
    }

    var second: Second {
        get { !spec.gradient ? .solid : spec.second == nil ? .auto : .custom }
        set {
            spec.gradient = newValue != .solid
            spec.second = newValue == .custom ? custom ?? ColorWallpaper.darker(spec.first) : nil
            choose(newValue == .solid ? .top : .bottom)
        }
    }

    var middleColor: ColorWallpaper.Oklch { spec.middle ?? ColorWallpaper.color(spec, at: spec.bias) }

    func choose(_ next: Stop) {
        stop = next
        let color: ColorWallpaper.Oklch
        switch next {
        case .top: color = spec.first
        case .bottom: color = spec.gradient ? spec.bottom : spec.first
        case .middle:
            color = middleColor
            spec.mid = color
        }
        pick = ColorWallpaper.pick(color, hue: pick.h)
    }

    /// Where the color is on the field.
    var place: ColorWallpaper.Hsv {
        var at = ColorWallpaper.hsv(pick.color, hue: pick.h)
        if at.v < 1e-3, let touched { at.s = touched }
        return at
    }

    func move(s: Double, v: Double) {
        touched = s
        take(ColorWallpaper.pick(ColorWallpaper.okhsv(pick.h, s, v), hue: pick.h), hue: pick.h)
    }

    func move(hue: Double) {
        let at = place
        take(ColorWallpaper.pick(ColorWallpaper.okhsv(hue, at.s, at.v), hue: hue), hue: hue)
    }

    private func take(_ next: ColorWallpaper.Pick, hue: Double) {
        pick = next
        pick.h = hue
        let color = pick.color
        switch stop {
        case .top: spec.first = color
        case .middle: spec.mid = color
        case .bottom:
            custom = color
            spec.gradient = true
            spec.second = color
        }
    }

    func move(bias: Double) {
        if stop != .middle { choose(.middle) }
        spec.bias = min(max(bias, ColorWallpaper.biasRange.lowerBound), ColorWallpaper.biasRange.upperBound)
    }

    func removeMiddle() {
        spec.mid = nil
        spec.bias = 0.5
        choose(.bottom)
    }

    var blend: PhotoWash.Blend {
        get { wash.blend }
        set {
            strengths[wash.blend] = wash.amount
            wash = PhotoWash.Wash(newValue, amount: strengths[newValue], saturation: wash.saturation)
        }
    }

    var strength: Double {
        get { wash.amount }
        set { wash.amount = newValue }
    }

    func load(_ data: Data) {
        guard let image = WallpaperPicture.photo(data, covering: 480) else {
            problem = "That file isn't a picture Quicksilver can read."
            return
        }
        problem = nil
        // A photo chosen here gets the blend at its own strength; the kept one keeps the strength it had.
        photo = data
        small = image
    }

    func removePhoto() {
        photo = nil
        small = nil
        wash = PhotoWash.Wash(.tint)
        strengths = [:]
    }
}

/// The editor: the wallpaper in the display's shape with its colors as dots
/// on it, the picker for the dot chosen beside it, and what sets it below.
struct WallpaperEditor: View {
    @State var model: WallpaperEditorModel
    let shape: CGFloat
    let close: () -> Void
    @State private var choosing = false

    private static let height: CGFloat = 220
    private var previewSize: CGSize { CGSize(width: min(max(Self.height * shape, 124), 520), height: Self.height) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                WallpaperPreview(model: model, size: previewSize)
                VStack(spacing: 10) {
                    ColorField(model: model)
                    HueStrip(model: model)
                }
                .frame(width: 260, height: Self.height)
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("Bottom color")
                    Picker("Bottom color", selection: $model.second) {
                        ForEach(WallpaperEditorModel.Second.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                GridRow {
                    Text("Photo")
                    HStack {
                        Button(model.photo == nil ? "Choose…" : "Change…") { choosing = true }
                        if model.photo != nil { Button("Remove") { model.removePhoto() } }
                    }
                }
                if model.photo != nil {
                    GridRow {
                        Text("Blend")
                        HStack(spacing: 12) {
                            Picker("Blend", selection: $model.blend) {
                                ForEach(offered, id: \.self) { Text($0.label) }
                            }
                            .labelsHidden().fixedSize()
                            Slider(value: $model.strength, in: 0...1) { Text("Strength") }
                                .labelsHidden().frame(width: 200)
                            Text(model.strength, format: .percent.precision(.fractionLength(0)))
                                .monospacedDigit().foregroundStyle(.secondary).lineLimit(1).frame(width: 44, alignment: .trailing)
                        }
                    }
                }
            }
            if let problem = model.problem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Toggle("Set on every Space", isOn: $model.everySpace)
                    .help("macOS sets one Space at a time. Quicksilver sets the others as you enter them, while it is running.")
                Spacer()
                Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
                Button("Set Wallpaper", action: set).keyboardShortcut(.defaultAction).disabled(model.isSetting)
            }
        }
        .padding(20)
        .fixedSize()
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                model.load(try Data(contentsOf: url))
            } catch { model.problem = error.localizedDescription }
        }
    }

    /// The blends, with one kept from Android that the menu no longer offers.
    private var offered: [PhotoWash.Blend] {
        PhotoWash.Blend.offered.contains(model.blend) ? PhotoWash.Blend.offered : PhotoWash.Blend.offered + [model.blend]
    }

    private func set() {
        model.isSetting = true
        model.problem = nil
        Task {
            defer { model.isSetting = false }
            do {
                MacWallpaper.shared.everySpace = model.everySpace
                try await MacWallpaper.shared.set(MacWallpaper.Kept(spec: model.look, photo: model.photo))
                close()
            } catch { model.problem = "The wallpaper wasn't set. \(error.localizedDescription)" }
        }
    }
}

private func swiftUIColor(_ color: ColorWallpaper.Oklch) -> Color {
    let c = ColorWallpaper.p3(color)
    return Color(.displayP3, red: c.x, green: c.y, blue: c.z)
}

private let corner = RoundedRectangle(cornerRadius: 10, style: .continuous)

/// A color in a white ring, seen on any color under it.
private struct Dot: View {
    let color: ColorWallpaper.Oklch
    var size: CGFloat = 22
    var letter: String?

    var body: some View {
        Circle().fill(swiftUIColor(color))
            .overlay { Circle().strokeBorder(.black.opacity(0.18), lineWidth: 0.5) }
            .overlay {
                if let letter {
                    Text(letter).font(.system(size: size * 0.46, weight: .semibold)).foregroundStyle(color.l > 0.66 ? .black : .white)
                }
            }
            .padding(2.5)
            .background(.white, in: Circle())
            .overlay { Circle().strokeBorder(.black.opacity(0.3), lineWidth: 0.5) }
            .frame(width: size, height: size)
    }
}

/// The wallpaper itself drawn small. A click on its top or bottom half
/// chooses that color; a Custom bottom adds the middle color's dot.
private struct WallpaperPreview: View {
    let model: WallpaperEditorModel
    let size: CGSize
    @State private var picture: CGImage?
    @State private var slide: CGFloat = 0
    @State private var sideways: Bool?

    private struct Request: Equatable {
        let look: ColorWallpaper.Spec
        let photo: ObjectIdentifier?
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let picture {
                Image(decorative: picture, scale: 2).resizable()
            } else {
                swiftUIColor(model.spec.first)
            }
            VStack(spacing: 0) {
                half(.top, "Top color", model.spec.first, letter: nil, at: .top)
                half(.bottom, "Bottom color", model.spec.gradient ? model.spec.bottom : model.spec.first, letter: letter, at: .bottom)
            }
            if model.second == .custom { middle }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named("preview"))
        .clipShape(corner)
        .overlay { corner.strokeBorder(.primary.opacity(0.18)) }
        // Only the latest look is drawn; the last picture stays until it is.
        .task(id: Request(look: model.look, photo: model.small.map(ObjectIdentifier.init))) {
            let (look, photo, w, h) = (model.look, model.small, Int(size.width * 2), Int(size.height * 2))
            let next = await Task.detached(priority: .userInitiated) { WallpaperPicture.draw(look, photo: photo, width: w, height: h) }.value
            if !Task.isCancelled { picture = next }
        }
    }

    private var letter: String? {
        switch model.second {
        case .solid: "S"
        case .auto: "A"
        case .custom: nil
        }
    }

    private func half(_ stop: WallpaperEditorModel.Stop, _ name: String, _ color: ColorWallpaper.Oklch, letter: String?, at edge: Alignment) -> some View {
        Button { model.choose(stop) } label: {
            Color.clear.overlay(alignment: edge) {
                Dot(color: color, size: model.stop == stop ? 28 : 20, letter: letter).frame(height: 28).padding(10)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(model.stop == stop ? .isSelected : [])
    }

    private var middle: some View {
        let has = model.spec.middle != nil
        return Dot(color: model.middleColor, size: model.stop == .middle ? 28 : has ? 20 : 17, letter: has ? nil : "+")
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
            .opacity(1 - min(abs(slide) / 80, 0.6))
            .offset(x: slide, y: model.spec.bias * size.height - 20)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("preview"))
                .onChanged { drag in
                    if model.stop != .middle { model.choose(.middle) }
                    if sideways == nil, hypot(drag.translation.width, drag.translation.height) > 4 {
                        sideways = abs(drag.translation.width) > abs(drag.translation.height)
                    }
                    switch sideways {
                    case true: slide = drag.translation.width
                    case false: model.move(bias: drag.location.y / size.height)
                    default: break
                    }
                }
                .onEnded { _ in
                    if sideways == true, abs(slide) > 40 { model.removeMiddle() }
                    slide = 0
                    sideways = nil
                })
            .contextMenu { if has { Button("Remove Middle Color") { model.removeMiddle() } } }
            .accessibilityElement()
            .accessibilityLabel(has ? "Middle color" : "Add a middle color")
            .accessibilityValue("\(Int((model.spec.bias * 100).rounded()))% down")
            .accessibilityAction { model.choose(.middle) }
            .accessibilityAdjustableAction { model.move(bias: model.spec.bias + ($0 == .increment ? 0.05 : -0.05)) }
            .accessibilityAction(named: "Remove") { if has { model.removeMiddle() } }
    }
}

/// Saturation across and brightness down for one hue, as Okhsv lays it out.
private struct ColorField: View {
    let model: WallpaperEditorModel

    var body: some View {
        let at = model.place
        FieldPicture(hue: model.pick.h).equatable()
            .overlay {
                GeometryReader { area in
                    Dot(color: model.pick.color, size: 24)
                        .position(x: min(max(at.s * area.size.width, 10), area.size.width - 10), y: min(max((1 - at.v) * area.size.height, 10), area.size.height - 10))
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                            model.move(s: min(max(drag.location.x / area.size.width, 0), 1), v: 1 - min(max(drag.location.y / area.size.height, 0), 1))
                        })
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Brightness")
            .accessibilityValue("\(Int((at.v * 100).rounded()))% bright, \(Int((at.s * 100).rounded()))% saturated")
            .accessibilityAdjustableAction { model.move(s: at.s, v: min(max(at.v + ($0 == .increment ? 0.05 : -0.05), 0), 1)) }
            .accessibilityAction(named: "More Saturated") { model.move(s: min(at.s + 0.05, 1), v: at.v) }
            .accessibilityAction(named: "Less Saturated") { model.move(s: max(at.s - 0.05, 0), v: at.v) }
    }

    /// Drawn again only when the hue changes.
    struct FieldPicture: View, Equatable {
        let hue: Double

        var body: some View {
            ZStack {
                if let image = WallpaperPicture.image(ColorWallpaper.field(hue: hue, columns: 96, rows: 72), width: 96, height: 72) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.high)
                }
            }
            .clipShape(corner)
            .overlay { corner.strokeBorder(.primary.opacity(0.18)) }
        }
    }
}

/// Every hue at one lightness and chroma, so none stands out.
private struct HueStrip: View {
    let model: WallpaperEditorModel
    private static let height: CGFloat = 24
    private static let hues = (0...36).map { swiftUIColor(ColorWallpaper.Oklch(ColorWallpaper.stripL, ColorWallpaper.stripC, Double($0) * 10)) }

    var body: some View {
        GeometryReader { area in
            let inset = Self.height / 2
            let across = area.size.width - 2 * inset
            Capsule().fill(LinearGradient(colors: Self.hues, startPoint: UnitPoint(x: inset / area.size.width, y: 0), endPoint: UnitPoint(x: 1 - inset / area.size.width, y: 0)))
                .overlay { Capsule().strokeBorder(.primary.opacity(0.18)) }
            Dot(color: model.pick.color, size: Self.height).position(x: inset + model.pick.h / 360 * across, y: Self.height / 2)
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { model.move(hue: min(max(($0.location.x - inset) / across, 0), 1) * 360) })
        }
        .frame(height: Self.height)
        .accessibilityElement()
        .accessibilityLabel("Hue")
        .accessibilityValue("\(Int(model.pick.h.rounded())) degrees")
        .accessibilityAdjustableAction { model.move(hue: min(max(model.pick.h + ($0 == .increment ? 5 : -5), 0), 360)) }
    }
}

#if DEBUG
/// `--render-wallpaper <folder>`: the window on sample colors and a sample
/// photo, light and dark, offscreen. It keeps and sets nothing.
@MainActor
enum WallpaperRender {
    static func render(into folder: URL) async -> [URL] {
        let photo = try? Data(contentsOf: URL(fileURLWithPath: "/System/Library/CoreServices/DefaultDesktop.heic"))
        func model(_ line: String, photo: Data? = nil, stop: WallpaperEditorModel.Stop = .top) -> WallpaperEditorModel {
            let model = WallpaperEditorModel(MacWallpaper.Kept(spec: ColorWallpaper.read(line)!, photo: photo))
            model.choose(stop)
            return model
        }
        let first = { WallpaperEditorModel(nil) }
        let custom = { model("gradient 0.80000 0.12000 90.000 0.30000 0.10000 280.000 mid 0.60000 0.20000 20.000 0.400", stop: .middle) }
        let duotone = { model("gradient 0.85000 0.12000 90.000 0.30000 0.12000 280.000 wash duotone 1.000", photo: photo, stop: .bottom) }
        var written: [URL] = []
        for (name, make) in [("wallpaper-first", first), ("wallpaper-custom", custom), ("wallpaper-photo", duotone)] {
            for dark in [false, true] {
                // The command's own window, unseen: a borderless stand-in once hid a crash in how this one is sized.
                let model = make()
                let window = WallpaperWindow.make()
                window.alphaValue = 0
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                WallpaperWindow.fill(window, model: model, shape: 1.6)
                window.center()
                window.orderFrontRegardless()
                // Suspended rather than spinning the run loop, so the preview's own task can draw.
                try? await Task.sleep(for: .seconds(1))
                // A photo adds a row and removing it takes the row away, so the window is resized while it is up.
                let had = model.photo
                let before = window.frame.height
                if had == nil, let photo { model.load(photo) } else { model.removePhoto() }
                try? await Task.sleep(for: .seconds(0.5))
                let between = window.frame.height
                if let had { model.load(had) } else { model.removePhoto() }
                try? await Task.sleep(for: .seconds(1))
                print("\(name) \(dark ? "dark" : "light") heights: \(before) \(between) \(window.frame.height)")
                // The frame view, which draws the title bar and the background.
                guard let host = window.contentView?.superview else { continue }
                let url = folder.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    if let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: url)) != nil { written.append(url) }
                }
                window.orderOut(nil)
            }
        }
        return written
    }
}
#endif
