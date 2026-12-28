import SwiftUI
import UniformTypeIdentifiers
import WallpaperKit

/// The sizes a finger needs more of than a pointer.
enum Touch {
    #if os(macOS)
    static let symbol: CGFloat = 15
    static let button: CGFloat = 32
    /// How far above and below the hue strip still moves it.
    static let around = (above: 0.0, below: 0.0)
    /// How wide a slider's thumb is, which stays inside the track's ends.
    static let thumb: CGFloat = 20
    #else
    static let symbol: CGFloat = 19
    static let button: CGFloat = 44
    static let around = (above: 6.0, below: 14.0)
    static let thumb: CGFloat = 38
    #endif
    /// How far a row of round buttons goes out at each side, so its symbols are under the preview's edge.
    static let inset: CGFloat = (button - symbol) / 2 - 1
}

extension WallpaperEditorModel.Effect {
    var symbol: String {
        switch self {
        case .curve: "pano"
        case .photo: "photo"
        case .texture: "checkerboard.rectangle"
        case .highlight: "lightbulb"
        }
    }
}

/// The bottom row: a button to add each effect there isn't, and at the right
/// the die, which puts another of Sanzo Wada's palettes in the colors' place.
struct EffectButtons: View {
    let model: WallpaperEditorModel
    @Binding var choosing: Bool

    var body: some View {
        HStack(spacing: 4) {
            if !model.has(.photo) { IconButton(name: "Add Photo", symbol: "photo") { choosing = true } }
            ForEach([WallpaperEditorModel.Effect.texture, .curve, .highlight].filter { !model.has($0) }, id: \.self) { effect in
                let off = effect == .highlight && !model.lights
                IconButton(name: off ? "Highlight needs a texture or a curve" : "Add \(effect.rawValue)", symbol: effect.symbol) { model.add(effect) }
                    .disabled(off)
            }
            Spacer()
            IconButton(name: "Random Colors", symbol: "dice") { model.randomize() }
        }
        .padding(.horizontal, -Touch.inset)
    }
}

/// The effects there are, a row for each: its icon, its kind, how much of it, and what takes it off.
struct EffectRows: View {
    @Bindable var model: WallpaperEditorModel
    @Binding var choosing: Bool

    /// Whether there is a row to show.
    static func any(_ model: WallpaperEditorModel) -> Bool { WallpaperEditorModel.Effect.allCases.contains(where: model.has) || moves(model) }
    private static func moves(_ model: WallpaperEditorModel) -> Bool { model.photo == nil && model.motion != .still }

    var body: some View {
        VStack(spacing: 0) {
            if model.has(.curve) {
                effect(.curve, AmountSlider(curve: model)) {
                    KindMenu("Curve", $model.axis, WallpaperCurve.Axis.allCases.map(Optional.some)) { $0?.label ?? "" }
                }
            }
            if model.has(.photo) {
                effect(.photo, AmountSlider("Photo strength", $model.strength, in: 0...1)) { KindMenu("Blend", $model.blend, model.blends, \.label) }
            }
            if model.has(.texture) {
                effect(.texture, AmountSlider("Texture depth", $model.depth, in: 0...1)) { KindMenu("Texture", $model.texture, WallpaperTexture.Kind.allCases, \.label) }
                row(AmountSlider("Texture size", $model.size, in: WallpaperTexture.sizeRange, stops: [0.5, 1, 1.5, 2])) { Color.clear } name: { Text("Size") } end: { Color.clear }
            }
            if model.has(.highlight) {
                effect(.highlight, AmountSlider("Highlight strength", $model.reflect, in: 0...1)) { Text("Highlight") }
            }
            if Self.moves(model) {
                let seconds = Int(model.seconds.rounded())
                row(AmountSlider("Duration", $model.seconds, in: WallpaperStore.secondsRange, stops: [30, 60, 90, 120, 150], step: 1, shows: "\(seconds) s", says: "\(seconds) seconds")) { Color.clear } name: { Text("Duration") } end: { Color.clear }
            }
        }
        .padding(.horizontal, -Touch.inset)
    }

    private func effect(_ effect: WallpaperEditorModel.Effect, _ slider: some View, @ViewBuilder name: () -> some View) -> some View {
        row(slider) {
            if effect == .photo {
                IconButton(name: "Choose Another Photo", symbol: "photo") { choosing = true }
            } else {
                IconLabel(symbol: effect.symbol).accessibilityHidden(true)
            }
        } name: { name() } end: {
            IconButton(name: "Remove \(effect.rawValue)", symbol: "minus") { model.remove(effect) }
        }
        .id(effect)
    }

    private func row(_ slider: some View, @ViewBuilder icon: () -> some View, @ViewBuilder name: () -> some View, @ViewBuilder end: () -> some View) -> some View {
        HStack(spacing: 8) {
            icon().frame(width: Touch.button)
            name().lineLimit(1).minimumScaleFactor(0.7).frame(width: 108, alignment: .leading)
            slider
            end().frame(width: Touch.button)
        }
        .frame(height: Touch.button)
    }
}

/// How much of an effect there is, with its value beside it. A thumb brought
/// near one of the `stops` marked under the track goes to it.
struct AmountSlider: View {
    let name: String
    @Binding var number: Double
    let range: ClosedRange<Double>
    let stops: [Double]
    let shows: String
    let says: String
    /// What a value is a whole number of.
    let step: Double
    @State private var held = false

    init(_ name: String, _ number: Binding<Double>, in range: ClosedRange<Double>, stops: [Double] = [0, 0.25, 0.5, 0.75, 1], step: Double = 0.01, shows: String? = nil, says: String? = nil) {
        (self.name, _number, self.range, self.stops, self.step) = (name, number, range, stops, step)
        self.shows = shows ?? Self.percent(number.wrappedValue)
        self.says = says ?? self.shows
    }

    /// The curve's, which bends either way.
    @MainActor init(curve model: WallpaperEditorModel) {
        self.init("Curve amount", Bindable(model).bend, in: WallpaperCurve.range, stops: [-1, -0.5, 0, 0.5, 1],
                  says: "\(Self.percent(abs(model.bend))) \(model.bend < 0 ? "concave" : "convex")")
    }

    private static func percent(_ number: Double) -> String {
        let whole = Int((number * 100).rounded())
        return whole < 0 ? "\u{2212}\(-whole)%" : "\(whole)%"
    }

    /// The stop a finger at `value` is held by.
    private func stop(_ value: Double) -> Double? { stops.first { abs($0 - value) <= (range.upperBound - range.lowerBound) * 0.03 } }

    var body: some View {
        HStack(spacing: 8) {
            Slider(value: Binding { number } set: { next in
                let value = held ? stop(next) ?? (next / step).rounded() * step : next
                if value != number { number = value }
            }, in: range) { Text(name) } onEditingChanged: { held = $0 }
                .labelsHidden().accessibilityValue(says).help(says)
                .background { marks }
            Text(shows).font(.system(size: 13)).monospacedDigit().foregroundStyle(.secondary)
                .fixedSize().frame(width: 42, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .sensoryFeedback(.selection, trigger: stop(number)) { _, next in held && next != nil }
    }

    private var marks: some View {
        GeometryReader { area in
            ForEach(stops, id: \.self) { stop in
                Capsule().fill(.primary.opacity(0.5)).frame(width: 2, height: 4)
                    .position(x: Touch.thumb / 2 + (stop - range.lowerBound) / (range.upperBound - range.lowerBound) * (area.size.width - Touch.thumb), y: area.size.height / 2 + 10)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// An effect's kind, which opens the menu of them, with `more` under them.
struct KindMenu<Kind: Hashable, More: View>: View {
    let name: String
    @Binding var kind: Kind
    let all: [Kind]
    let label: (Kind) -> String
    let more: More

    init(_ name: String, _ kind: Binding<Kind>, _ all: [Kind], _ label: @escaping (Kind) -> String, @ViewBuilder more: () -> More = { EmptyView() }) {
        (self.name, _kind, self.all, self.label, self.more) = (name, kind, all, label, more())
    }

    var body: some View {
        Menu {
            Picker(name, selection: $kind) { ForEach(all, id: \.self) { Text(label($0)) } }
                .pickerStyle(.inline).labelsHidden()
            more
        } label: {
            HStack(spacing: 5) {
                Text(label(kind))
                Image(systemName: "chevron.down").imageScale(.small).foregroundStyle(.secondary)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel("\(name): \(label(kind))")
    }
}

extension WallpaperEditorModel {
    /// The blends, with one kept from Android that the menu no longer offers.
    var blends: [PhotoWash.Blend] { PhotoWash.Blend.offered.contains(blend) ? PhotoWash.Blend.offered : PhotoWash.Blend.offered + [blend] }
}

/// A round button's symbol.
private struct IconLabel: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol).font(.system(size: Touch.symbol)).frame(width: Touch.button, height: Touch.button).contentShape(Circle())
    }
}

/// A round button with a symbol.
private struct IconButton: View {
    let name: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { IconLabel(symbol: symbol) }
            .buttonStyle(.plain)
            .help(name)
            .accessibilityLabel(name)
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
/// bottom adds the middle color's dot. In its bottom corners are the menu of
/// the gradient's types and what turns it over.
struct WallpaperPreview: View {
    @Bindable var model: WallpaperEditorModel
    let size: CGSize
    /// The size of the wallpaper, of which this shows the middle. Nil is `size`.
    var picture: CGSize?
    var shape = UnevenRoundedRectangle(cornerRadii: .init(topLeading: 10, bottomLeading: 10, bottomTrailing: 10, topTrailing: 10), style: .continuous)
    /// Whether the colors' dots are shown.
    var dots = true
    /// How far in from the left the dots are, on the phone, which has the type and the swap in its own row. Nil centers them.
    var inset: CGFloat?
    /// How far down the end colors' dots are, to their centers. Nil has them near the edges.
    var ends: (top: CGFloat, bottom: CGFloat)?
    /// How far down the middle color's dot goes. Nil is the whole height.
    var middles: ClosedRange<CGFloat>?
    /// Whether the picker is shown, on the phone: a tap beside the dots puts it away or brings it back, and one on a dot brings it.
    var picking: Binding<Bool> = .constant(true)
    @State private var slide: CGFloat = 0
    @State private var sideways: Bool?

    var body: some View {
        ZStack(alignment: .top) {
            LayerPreview(kept: model.shown, version: model.version)
                .frame(width: picture?.width, height: picture?.height)
                .frame(width: size.width, height: size.height)
            if dots { colors }
            if inset == nil { corners }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named("preview"))
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.18)) }
    }

    @ViewBuilder private var colors: some View {
        if inset != nil {
            Button { picking.wrappedValue.toggle() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(picking.wrappedValue ? "Hide color picker" : "Show color picker")
        }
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

    private var corners: some View {
        HStack {
            typeMenu
            Spacer(minLength: 0)
            Button { model.swap() } label: { cornerIcon("arrow.up.arrow.down") }
                .buttonStyle(.plain)
                .disabled(model.second == .solid)
                .help("Swap Colors")
                .accessibilityLabel("Swap Colors")
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private var typeMenu: some View {
        Menu {
            Picker("Gradient", selection: $model.second) { ForEach(WallpaperEditorModel.Second.allCases, id: \.self) { Text($0.rawValue) } }
                .pickerStyle(.inline).labelsHidden()
        } label: { cornerIcon("a.circle") }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .help("Gradient: \(model.second.rawValue)")
            .accessibilityLabel("Gradient")
            .accessibilityValue(model.second.rawValue)
            .accessibilityIdentifier("type")
    }

    /// White with a shadow, so that it shows on any color. As high as the bottom color's dot is.
    private func cornerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: Touch.symbol, weight: .medium)).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.55), radius: 1.5)
            .frame(width: Touch.button, height: 48).contentShape(Rectangle())
    }

    private func part(_ stop: WallpaperEditorModel.Stop, _ name: String, _ color: ColorWallpaper.Oklch, letter: String?, at edge: VerticalAlignment) -> some View {
        let dot = Dot(color: color, size: model.stop == stop ? 28 : 20, letter: letter)
        let place = Alignment(horizontal: inset == nil ? .center : .leading, vertical: edge)
        return Button {
            model.choose(stop)
            picking.wrappedValue = true
        } label: {
            if inset == nil {
                Color.clear.overlay(alignment: place) { dot.frame(height: 28).padding(10) }.contentShape(Rectangle())
            } else {
                dot.frame(width: 44, height: 44).contentShape(Circle())
            }
        }
        .buttonStyle(.plain)
        .padding(.top, edge == .top ? ends.map { $0.top - 22 } ?? 0 : 0)
        .padding(.bottom, edge == .bottom ? ends.map { size.height - $0.bottom - 22 } ?? 0 : 0)
        .padding(.leading, inset.map { $0 - 22 } ?? 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place)
        .accessibilityLabel(name)
        .accessibilityAddTraits(model.stop == stop ? .isSelected : [])
    }

    private var middle: some View {
        let has = model.spec.middle != nil
        let range = middles ?? 0...size.height
        let length = range.upperBound - range.lowerBound
        return Dot(color: model.middleColor, size: model.stop == .middle ? 28 : has ? 20 : 17, letter: has ? nil : "+")
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
            .opacity(1 - min(abs(slide) / 80, 0.6))
            .offset(x: slide + (inset.map { $0 - size.width / 2 } ?? 0), y: range.lowerBound + model.spec.bias * length - 20)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("preview"))
                .onChanged { drag in
                    if model.stop != .middle { model.choose(.middle) }
                    if sideways == nil, hypot(drag.translation.width, drag.translation.height) > 4 {
                        sideways = abs(drag.translation.width) > abs(drag.translation.height)
                    }
                    switch sideways {
                    case true: slide = drag.translation.width
                    case false: model.move(bias: (drag.location.y - range.lowerBound) / length)
                    default: break
                    }
                }
                .onEnded { _ in
                    if sideways == true, abs(slide) > 40 { model.removeMiddle() }
                    if sideways == nil { picking.wrappedValue = true }
                    slide = 0
                    sideways = nil
                })
            .contextMenu { if has { Button("Remove Middle Color") { model.removeMiddle() } } }
            .accessibilityElement()
            .accessibilityLabel(has ? "Middle color" : "Add a middle color")
            .accessibilityValue("\(Int((model.spec.bias * 100).rounded()))% down")
            .accessibilityAction {
                model.choose(.middle)
                picking.wrappedValue = true
            }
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
            drawing.show(kept, size: bounds.size, scale: 2, live: true)
            #else
            drawing.show(kept, size: bounds.size, scale: max(traitCollection.displayScale, 1), live: true)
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

/// The field with the strip of hues joined under it, together as tall as the preview beside them.
struct ColorPanel: View {
    let model: WallpaperEditorModel

    var body: some View {
        VStack(spacing: 2) {
            ColorField(model: model)
            HueStrip(model: model)
        }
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

    /// Drawn again only when the hue changes, off the main actor. The last one stays until then.
    struct FieldPicture: View, Equatable {
        let hue: Double
        @State private var image: CGImage?
        @State private var wanted: Double?
        @State private var drawing = false
        private static let edge = UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10, style: .continuous)

        nonisolated static func == (a: Self, b: Self) -> Bool { a.hue == b.hue }

        var body: some View {
            ZStack {
                if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(Self.edge)
            .overlay { Self.edge.strokeBorder(.primary.opacity(0.18)) }
            .onChange(of: hue, initial: true) { _, next in
                wanted = next
                guard !drawing else { return }
                drawing = true
                Task {
                    // Those that come while one is drawn are passed over for the newest.
                    while let next = wanted {
                        wanted = nil
                        image = await Self.draw(next)
                    }
                    drawing = false
                }
            }
        }

        @concurrent private static func draw(_ hue: Double) async -> CGImage? {
            WallpaperPicture.image(ColorWallpaper.field(hue: hue, columns: 96, rows: 72), width: 96, height: 72)
        }
    }
}

/// Every hue at nearly one lightness and chroma, so none stands out.
private struct HueStrip: View {
    let model: WallpaperEditorModel
    private static let height: CGFloat = 24
    private static let edge = UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, style: .continuous)
    private static let hues = ColorWallpaper.hues(0.15).map(swiftUIColor)

    var body: some View {
        GeometryReader { area in
            let inset = Self.height / 2
            let across = area.size.width - 2 * inset
            Self.edge.fill(LinearGradient(colors: Self.hues, startPoint: UnitPoint(x: inset / area.size.width, y: 0), endPoint: UnitPoint(x: 1 - inset / area.size.width, y: 0)))
                .overlay { Self.edge.strokeBorder(.primary.opacity(0.18)) }
            Circle().fill(.white).frame(width: Self.height * 2 / 3, height: Self.height * 2 / 3)
                .position(x: inset + model.pick.h / 360 * across, y: Self.height / 2)
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { model.move(hue: min(max(($0.location.x - inset) / across, 0), 1) * 360) })
                .padding(.top, -Touch.around.above).padding(.bottom, -Touch.around.below)
        }
        .frame(height: Self.height)
        .accessibilityElement()
        .accessibilityLabel("Hue")
        .accessibilityValue("\(Int(model.pick.h.rounded())) degrees")
        .accessibilityAdjustableAction { model.move(hue: min(max(model.pick.h + ($0 == .increment ? 5 : -5), 0), 360)) }
    }
}
