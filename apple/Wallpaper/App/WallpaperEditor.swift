import AppKit
import WallpaperKit
import SwiftUI
import UniformTypeIdentifiers

/// What the window has chosen so far. Each change is saved.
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
    var motion: WallpaperStore.Motion
    var seconds: Double
    /// Counts the photos chosen and removed.
    private(set) var photoVersion = 0
    var problem: String?
    /// The saturation last touched along the field's bottom, where every one is black.
    private var touched: Double?
    /// The colors Custom had when it was left, and the color it left in their place: Custom brings them back while that one is unchanged.
    private var left: (spec: ColorWallpaper.Spec, color: ColorWallpaper.Oklch)?
    private var strengths: [PhotoWash.Blend: Double] = [:]

    init(_ kept: WallpaperStore.Kept) {
        var spec = kept.spec
        motion = kept.motion
        seconds = kept.seconds
        let kept = (wash: spec.wash, photo: kept.photo)
        spec.wash = nil
        self.spec = spec
        pick = ColorWallpaper.pick(spec.first, hue: spec.first.h)
        wash = kept.wash.flatMap { $0.blend == .none ? nil : $0 } ?? PhotoWash.Wash(.tint, amount: kept.photo == nil ? nil : 0, saturation: kept.wash?.saturation ?? 1)
        if let data = kept.photo { load(data) }
        photoVersion = 0
    }

    /// The colors with the wash, when there is a photo to wash. A bare photo keeps its wash: the line says there is a photo.
    var look: ColorWallpaper.Spec {
        var look = spec
        look.wash = photo == nil ? nil : wash
        return look
    }

    var kept: WallpaperStore.Kept { .init(spec: look, photo: photo, motion: motion, seconds: seconds) }

    /// What a save depends on.
    struct Version: Equatable {
        let look: ColorWallpaper.Spec
        let motion: WallpaperStore.Motion
        let seconds: Double
        let photo: Int
    }

    var version: Version { Version(look: look, motion: motion, seconds: seconds, photo: photoVersion) }

    var second: Second {
        get { !spec.gradient ? .solid : spec.second == nil ? .auto : .custom }
        set {
            let (from, was) = (spec, second)
            guard newValue != was else { return }
            if newValue == .custom {
                if let left, left.color == from.first {
                    (spec.first, spec.second, spec.mid, spec.bias) = (left.spec.first, left.spec.second, left.spec.mid, left.spec.bias)
                } else if from.isAuto {
                    spec = from.chosen
                } else {
                    spec.second = from.bottom
                }
            } else {
                // Auto's one color is the middle of its gradient.
                if newValue == .auto && was == .custom { spec.first = ColorWallpaper.color(from, at: from.bias) }
                (spec.second, spec.mid, spec.bias) = (nil, nil, 0.5)
            }
            spec.gradient = newValue != .solid
            if was == .custom { left = (from, spec.first) }
            choose(newValue == .custom ? .bottom : .top)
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

    /// The last texture there was, which Texture brings back.
    private var lastTexture = WallpaperTexture.Texture(.damask)

    /// The texture's kind; another keeps the depth and size there are.
    var texture: WallpaperTexture.Kind {
        get { (spec.texture ?? lastTexture).kind }
        set { spec.texture?.kind = newValue }
    }

    /// Puts a texture in the photo's place.
    func addTexture() {
        if photo != nil { removePhoto() }
        if spec.texture == nil { spec.texture = lastTexture }
    }

    func removeTexture() {
        if let texture = spec.texture { lastTexture = texture }
        spec.texture = nil
    }

    var depth: Double {
        get { spec.texture?.depth ?? 0 }
        set { spec.texture?.depth = newValue }
    }

    var size: Double {
        get { spec.texture?.size ?? 1 }
        set { spec.texture?.size = newValue }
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
            problem = "That file isn't a picture Artifact Wallpaper can read."
            return
        }
        problem = nil
        removeTexture()
        // A photo chosen here gets the blend at its own strength; the kept one keeps the strength it had.
        photo = data
        small = image
        photoVersion += 1
    }

    func removePhoto() {
        photo = nil
        small = nil
        photoVersion += 1
        wash = PhotoWash.Wash(.tint)
        strengths = [:]
    }
}

/// The editor: the wallpaper in the display's shape with its colors as dots
/// on it and the picker for the dot chosen beside it, under the menus and
/// over the sliders, as Android's sheet has them.
struct WallpaperEditor: View {
    @State var model: WallpaperEditorModel
    let shape: CGFloat
    @State private var saved: WallpaperEditorModel.Version?
    @State private var choosing = false

    /// The preview's and the field's.
    private static let height: CGFloat = 220
    private static let gap: CGFloat = 10
    private var previewSize: CGSize { CGSize(width: min(max(Self.height * shape, 124), 520), height: Self.height) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 4) {
                imageMenu
                if model.photo != nil { blendMenu } else if model.spec.texture != nil { textureMenu }
                motionMenu
            }
            HStack(spacing: 16) {
                VStack(spacing: Self.gap) {
                    WallpaperPreview(model: model, size: previewSize)
                    typeMenu
                }
                .frame(width: previewSize.width)
                VStack(spacing: Self.gap) {
                    ColorField(model: model)
                    HueStrip(model: model)
                }
                .frame(width: 260)
            }
            .frame(height: Self.height + Self.gap + HueStrip.height)
            if model.photo != nil {
                slider("Strength", $model.strength, in: 0...1)
            } else {
                if model.spec.texture != nil {
                    slider("Depth", $model.depth, in: 0...1)
                    slider("Size", $model.size, in: WallpaperTexture.sizeRange)
                }
                if model.motion != .still {
                    slider("Duration", $model.seconds, in: WallpaperStore.secondsRange, value: "\(Int(model.seconds.rounded())) s")
                }
            }
            if let problem = model.problem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Text("Choose Artifact Wallpaper in System Settings to show it. Changes here then appear on the desktop.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
                Button("Open Wallpaper Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!)
                }
            }
        }
        .frame(width: previewSize.width + 16 + 260)
        .padding(20)
        .fixedSize()
        .task(id: model.version) { await save() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                model.load(try Data(contentsOf: url))
            } catch { model.problem = error.localizedDescription }
        }
    }

    /// What the colors lie on, a photo or a texture, each in the other's place.
    private var imageMenu: some View {
        IconMenu("Photo or Texture", symbol: "photo.on.rectangle") {
            Button("Choose Photo…", systemImage: "photo") { choosing = true }
            Button("Texture", systemImage: "checkerboard.rectangle") { model.addTexture() }
            if model.photo != nil {
                Button("Remove", systemImage: "trash", role: .destructive) { model.removePhoto() }
            } else if model.spec.texture != nil {
                Button("Remove", systemImage: "trash", role: .destructive) { model.removeTexture() }
            }
        }
    }

    private var blendMenu: some View {
        IconMenu("Blend: \(model.blend.label)", symbol: "square.3.layers.3d") {
            Picker("Blend", selection: $model.blend) { ForEach(offered, id: \.self) { Text($0.label) } }
                .pickerStyle(.inline).labelsHidden()
        }
    }

    private var textureMenu: some View {
        IconMenu("Texture: \(model.texture.label)", symbol: "checkerboard.rectangle") {
            Picker("Texture", selection: $model.texture) { ForEach(WallpaperTexture.Kind.allCases, id: \.self) { Text($0.label) } }
                .pickerStyle(.inline).labelsHidden()
        }
    }

    private var motionMenu: some View {
        IconMenu("Motion: \(model.motion.label)", symbol: "wand.and.stars") {
            if model.photo != nil {
                Text("A photo stays still.")
            } else {
                Picker("Motion", selection: $model.motion) { ForEach(WallpaperStore.Motion.allCases, id: \.self) { Text($0.label) } }
                    .pickerStyle(.inline).labelsHidden()
            }
        }
    }

    /// The gradient's type under its preview: a capsule as tall as the hue strip beside it.
    private var typeMenu: some View {
        Menu {
            Picker("Bottom color", selection: $model.second) { ForEach(WallpaperEditorModel.Second.allCases, id: \.self) { Text($0.rawValue) } }
                .pickerStyle(.inline).labelsHidden()
        } label: {
            HStack {
                Text(model.second.rawValue)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down").imageScale(.small).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(height: HueStrip.height)
            .background(.primary.opacity(0.08), in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel("Bottom color")
        .accessibilityValue(model.second.rawValue)
    }

    /// A slider under the picker, with its name at its left and its value, a percentage unless given, at its right.
    private func slider(_ name: String, _ number: Binding<Double>, in range: ClosedRange<Double>, value: String? = nil) -> some View {
        HStack(spacing: 12) {
            Text(name).frame(width: 72, alignment: .leading)
            Slider(value: number, in: range) { Text(name) }.labelsHidden()
            Text(value ?? number.wrappedValue.formatted(.percent.precision(.fractionLength(0))))
                .monospacedDigit().foregroundStyle(.secondary).lineLimit(1).frame(width: 48, alignment: .trailing)
        }
    }

    /// The blends, with one kept from Android that the menu no longer offers.
    private var offered: [PhotoWash.Blend] {
        PhotoWash.Blend.offered.contains(model.blend) ? PhotoWash.Blend.offered : PhotoWash.Blend.offered + [model.blend]
    }

    /// Saves once the changes pause.
    private func save() async {
        let version = model.version
        guard let last = saved else { saved = version; return }
        guard version != last else { return }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        do {
            try WallpaperStore.save(model.kept, photoChanged: version.photo != last.photo)
            saved = version
        } catch { model.problem = "The settings weren't saved. \(error.localizedDescription)" }
    }
}

/// A round button with a symbol that opens a menu.
private struct IconMenu<Items: View>: View {
    let name: String
    let symbol: String
    let items: Items

    init(_ name: String, symbol: String, @ViewBuilder items: () -> Items) {
        self.name = name
        self.symbol = symbol
        self.items = items()
    }

    var body: some View {
        Menu { items } label: {
            Image(systemName: symbol).font(.system(size: 15)).frame(width: 32, height: 32).contentShape(Circle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help(name)
        .accessibilityLabel(name)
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
/// chooses that color; Auto's one color is in the middle, and a Custom
/// bottom adds the middle color's dot.
private struct WallpaperPreview: View {
    let model: WallpaperEditorModel
    let size: CGSize
    @State private var slide: CGFloat = 0
    @State private var sideways: Bool?

    var body: some View {
        ZStack(alignment: .top) {
            LayerPreview(kept: model.kept, version: model.version)
            if model.second == .auto {
                part(.top, "Color", model.spec.first, letter: nil, at: .center)
            } else {
                VStack(spacing: 0) {
                    part(.top, "Top color", model.spec.first, letter: nil, at: .top)
                    part(.bottom, "Bottom color", model.spec.gradient ? model.spec.bottom : model.spec.first, letter: model.second == .solid ? "S" : nil, at: .bottom)
                }
            }
            if model.second == .custom { middle }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named("preview"))
        .clipShape(corner)
        .overlay { corner.strokeBorder(.primary.opacity(0.18)) }
    }

    private func part(_ stop: WallpaperEditorModel.Stop, _ name: String, _ color: ColorWallpaper.Oklch, letter: String?, at edge: Alignment) -> some View {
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

/// The wallpaper as the extension draws it.
private struct LayerPreview: NSViewRepresentable {
    let kept: WallpaperStore.Kept
    let version: WallpaperEditorModel.Version

    final class Host: NSView {
        let drawing = WallpaperLayer()
        var version: WallpaperEditorModel.Version?
        var kept: WallpaperStore.Kept?

        override init(frame: NSRect) {
            super.init(frame: frame)
            // Inside the view's own layer, which AppKit positions.
            wantsLayer = true
            layer?.addSublayer(drawing.root)
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func layout() {
            super.layout()
            draw()
        }

        func draw() {
            guard let kept, bounds.width > 0 else { return }
            drawing.show(kept, size: bounds.size, scale: 2)
        }
    }

    func makeNSView(context: Context) -> Host { Host() }

    func updateNSView(_ view: Host, context: Context) {
        guard view.version != version else { return }
        view.version = version
        view.kept = kept
        view.draw()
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
    static let height: CGFloat = 24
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
