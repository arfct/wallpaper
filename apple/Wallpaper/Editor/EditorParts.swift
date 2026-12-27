import SwiftUI
import UniformTypeIdentifiers
import WallpaperKit

/// The sizes a finger needs more of than a pointer.
enum Touch {
    #if os(macOS)
    static let symbol: CGFloat = 15
    static let button: CGFloat = 32
    static let strip: CGFloat = 24
    #else
    static let symbol: CGFloat = 19
    static let button: CGFloat = 44
    static let strip: CGFloat = 32
    #endif
}

/// Puts one of Sanzo Wada's palettes in the colors' place, another each time.
struct RandomButton: View {
    let model: WallpaperEditorModel

    var body: some View {
        Button { model.randomize() } label: { IconLabel(symbol: "dice") }
            .buttonStyle(.plain)
            .help("Random Colors")
            .accessibilityLabel("Random Colors")
    }
}

/// What the colors lie on, a photo or a texture, each in the other's place,
/// and the menu of the one there is: a photo's blends or the textures.
struct ImageMenus: View {
    @Bindable var model: WallpaperEditorModel
    @Binding var choosingFile: Bool
    /// The photo library's picker, where there is one.
    var choosingPhoto: Binding<Bool>?

    var body: some View {
        imageMenu
        if model.photo != nil { blendMenu } else if model.spec.texture != nil { textureMenu }
        curveMenu
    }

    private var imageMenu: some View {
        IconMenu("Photo or Texture", symbol: "photo.on.rectangle") {
            Button("Choose File…", systemImage: "folder") { choosingFile = true }
            if let choosingPhoto { Button("Choose Photo…", systemImage: "photo") { choosingPhoto.wrappedValue = true } }
            Button("Add Texture", systemImage: "checkerboard.rectangle") { model.addTexture() }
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

    private var curveMenu: some View {
        IconMenu("Curve: \(model.axis?.label ?? "Flat")", symbol: "perspective") {
            Picker("Curve", selection: $model.axis) {
                Text("Flat").tag(WallpaperCurve.Axis?.none)
                ForEach(WallpaperCurve.Axis.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
            }
            .pickerStyle(.inline).labelsHidden()
        }
    }

    /// The blends, with one kept from Android that the menu no longer offers.
    private var offered: [PhotoWash.Blend] {
        PhotoWash.Blend.offered.contains(model.blend) ? PhotoWash.Blend.offered : PhotoWash.Blend.offered + [model.blend]
    }
}

/// The gradient's type under its preview: a capsule as tall as the hue strip beside it.
struct TypeMenu: View {
    @Bindable var model: WallpaperEditorModel

    var body: some View {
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
        .accessibilityIdentifier("type")
    }
}

/// The sliders under the picker, for what there is to set.
struct EditorSliders: View {
    @Bindable var model: WallpaperEditorModel

    @ViewBuilder var body: some View {
        if model.axis != nil { slider("Curve", $model.bend, in: WallpaperCurve.range) }
        if model.photo != nil {
            slider("Strength", $model.strength, in: 0...1)
        } else {
            if model.spec.texture != nil {
                slider("Depth", $model.depth, in: 0...1)
                slider("Size", $model.size, in: WallpaperTexture.sizeRange)
            }
            slider("Lightbox", $model.reflect, in: 0...1)
            if model.motion != .still {
                slider("Duration", $model.seconds, in: WallpaperStore.secondsRange, value: "\(Int(model.seconds.rounded())) s")
            }
        }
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
}

/// A round button's symbol.
private struct IconLabel: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol).font(.system(size: Touch.symbol)).frame(width: Touch.button, height: Touch.button).contentShape(Circle())
    }
}

/// A round button with a symbol that opens a menu.
struct IconMenu<Items: View>: View {
    let name: String
    let symbol: String
    let items: Items

    init(_ name: String, symbol: String, @ViewBuilder items: () -> Items) {
        self.name = name
        self.symbol = symbol
        self.items = items()
    }

    var body: some View {
        Menu { items } label: { IconLabel(symbol: symbol) }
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
struct WallpaperPreview: View {
    let model: WallpaperEditorModel
    let size: CGSize
    @State private var slide: CGFloat = 0
    @State private var sideways: Bool?

    var body: some View {
        ZStack(alignment: .top) {
            LayerPreview(kept: model.shown, version: model.version)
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

/// The wallpaper as it is drawn for the screen.
struct LayerPreview {
    let kept: WallpaperStore.Kept
    let version: WallpaperEditorModel.Version

    #if os(macOS)
    typealias Base = NSView
    #else
    typealias Base = UIView
    #endif

    final class Host: Base {
        private let drawing = WallpaperLayer()
        private var version: WallpaperEditorModel.Version?
        private var kept: WallpaperStore.Kept?

        override init(frame: CGRect) {
            super.init(frame: frame)
            // Inside the view's own layer, which the system positions.
            #if os(macOS)
            wantsLayer = true
            layer?.addSublayer(drawing.root)
            #else
            layer.addSublayer(drawing.root)
            #endif
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        #if os(macOS)
        override func layout() {
            super.layout()
            draw()
        }
        #else
        override func layoutSubviews() {
            super.layoutSubviews()
            draw()
        }
        #endif

        func show(_ next: LayerPreview) {
            guard version != next.version else { return }
            version = next.version
            kept = next.kept
            draw()
        }

        private func draw() {
            guard let kept, bounds.width > 0 else { return }
            #if os(macOS)
            drawing.show(kept, size: bounds.size, scale: 2)
            #else
            drawing.show(kept, size: bounds.size, scale: max(traitCollection.displayScale, 1))
            #endif
        }
    }
}

#if os(macOS)
extension LayerPreview: NSViewRepresentable {
    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) { view.show(self) }
}
#else
extension LayerPreview: UIViewRepresentable {
    func makeUIView(context: Context) -> Host { Host() }
    func updateUIView(_ view: Host, context: Context) { view.show(self) }
}
#endif

extension View {
    /// Files' picker for a picture, which `model` then loads.
    func pictureImporter(isPresented: Binding<Bool>, model: WallpaperEditorModel) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                model.load(try Data(contentsOf: url))
            } catch { model.problem = error.localizedDescription }
        }
    }
}

/// Saturation across and brightness down for one hue, as Okhsv lays it out.
struct ColorField: View {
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
struct HueStrip: View {
    let model: WallpaperEditorModel
    static let height = Touch.strip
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
