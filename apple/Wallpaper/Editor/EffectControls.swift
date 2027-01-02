import SwiftUI
import WallpaperKit

/// The effects, and over them the row for the one selected: its kind, how
/// much of it, and its switch. Choosing one that is off turns it on.
struct EffectControls: View {
    typealias Effect = WallpaperEditorModel.Effect
    @Bindable var model: WallpaperEditorModel
    @Binding var selected: Effect?
    @Binding var picking: Bool
    @Binding var choosingFile: Bool
    @Binding var choosingPhoto: Bool

    /// Those after the photo. Only the Mac's wallpaper moves.
    #if os(macOS)
    private static let offered: [Effect] = [.texture, .curve, .highlight, .motion]
    #else
    private static let offered: [Effect] = [.texture, .curve, .highlight]
    #endif
    private static let row: CGFloat = 44
    /// As wide as the iPhone's switch.
    private static let toggle: CGFloat = 64
    private static let gap: CGFloat = 12
    private static let effects: CGFloat = 60
    /// How many rows are over the effects: a texture has its size too, a photo its blur, and the colors how they lie over a photo.
    static func rows(_ selected: Effect?, _ model: WallpaperEditorModel) -> Int { selected == .texture || selected == .photo || selected == nil && model.has(.photo) ? 2 : 1 }
    static func height(rows: Int) -> CGFloat { CGFloat(rows) * row + gap + 1 + gap + effects }

    var body: some View {
        VStack(spacing: Self.gap) {
            VStack(spacing: 0) { settings }.tint(.white)
            Rectangle().fill(.white.opacity(0.25)).frame(height: 1)
            HStack(spacing: 0) {
                button(nil)
                Spacer(minLength: 0)
                photo
                ForEach(Self.offered, id: \.self) { effect in
                    Spacer(minLength: 0)
                    button(effect)
                }
            }
            .frame(height: Self.effects, alignment: .top)
        }
    }

    @ViewBuilder private var settings: some View {
        switch selected {
        case nil:
            row(Spacer(minLength: 0), room: 88) {
                KindMenu("Gradient", $model.second, WallpaperEditorModel.Second.allCases, \.rawValue)
            } end: {
                HStack(spacing: 0) {
                    icon("Swap Colors", "arrow.up.arrow.down") { model.swap() }.disabled(model.second == .solid)
                    icon("Random Colors", "dice") { model.randomize() }
                }
            }
            if model.has(.photo) {
                row(AmountSlider("Photo strength", $model.strength, in: 0...1)) { KindMenu("Blend", $model.blend, model.blends, \.label) } end: { Color.clear }
            }
        case .photo:
            HStack(spacing: 8) {
                choice("Photos", "photo") { choosingPhoto = true }.accessibilityLabel("Choose Photo…")
                choice("Files", "folder") { choosingFile = true }.accessibilityLabel("Choose File…")
                Spacer(minLength: 0)
                toggle(.photo)
            }
            .frame(height: Self.row)
            // Only a texture blurs the photo.
            row(AmountSlider("Image blur", $model.blur, in: PhotoWash.blurRange, stops: [0, 0.5, 1, 1.5, 2]), on: model.has(.texture) && model.has(.photo)) { Text("Blur") } end: { Color.clear }
        case .texture:
            row(AmountSlider("Texture depth", $model.depth, in: 0...1), on: model.has(.texture)) {
                KindMenu("Texture", $model.texture, WallpaperTexture.Kind.allCases, \.label)
            } end: { toggle(.texture) }
            row(AmountSlider("Texture size", $model.size, in: WallpaperTexture.sizeRange, stops: [0.5, 1, 1.5, 2]), on: model.has(.texture)) { Text("Size") } end: { Color.clear }
        case .curve:
            row(AmountSlider(curve: model), on: model.has(.curve)) {
                KindMenu("Curve", $model.axis, WallpaperCurve.Axis.allCases, \.label)
            } end: { toggle(.curve) }
        case .highlight:
            row(AmountSlider("Highlight strength", $model.reflect, in: 0...1), on: model.has(.highlight)) { Text("Highlight") } end: { toggle(.highlight) }
        case .motion:
            let seconds = Int(model.seconds.rounded())
            row(AmountSlider("Duration", $model.seconds, in: WallpaperStore.secondsRange, stops: [30, 60, 90, 120, 150], step: 1, shows: "\(seconds) s", says: "\(seconds) seconds"), on: model.has(.motion)) {
                KindMenu("Motion", $model.moves, WallpaperStore.Motion.allCases.filter { $0 != .still }, \.label)
            } end: { toggle(.motion) }
        }
    }

    /// `name` is as wide as its menu, and `room` is the width for what is at its end. What is off is dimmed, all but its switch.
    private func row(_ slider: some View, on: Bool = true, name wide: CGFloat = 108, room: CGFloat = Self.toggle, @ViewBuilder name: () -> some View, @ViewBuilder end: () -> some View) -> some View {
        HStack(spacing: 8) {
            Group {
                name().lineLimit(1).minimumScaleFactor(0.7).frame(width: wide, alignment: .leading)
                slider
            }
            .disabled(!on).opacity(on ? 1 : 0.4)
            end().frame(width: room, alignment: .trailing)
        }
        .frame(height: Self.row)
    }

    private func choice(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: symbol).lineLimit(1).padding(.horizontal, 14).frame(height: 36)
                .background(.white.opacity(0.22), in: .capsule).frame(height: Self.row).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func icon(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 19)).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .help(name)
            .accessibilityLabel(name)
    }

    private func toggle(_ effect: Effect) -> some View {
        Toggle(effect.title, isOn: Binding { model.has(effect) } set: { $0 ? model.add(effect) : model.remove(effect) })
            .toggleStyle(.switch).labelsHidden().tint(.green)
    }

    @ViewBuilder private var sources: some View {
        Button("Choose Photo…", systemImage: "photo") { choosingPhoto = true }
        Button("Choose File…", systemImage: "folder") { choosingFile = true }
    }

    /// Opens the menu of sources until there is a photo.
    @ViewBuilder private var photo: some View {
        if model.holdsPhoto {
            button(.photo)
        } else {
            Menu { sources } label: { EffectLabel(effect: .photo, selected: false, on: false) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .accessibilityLabel(Effect.photo.title)
        }
    }

    private func button(_ effect: Effect?) -> some View {
        Button {
            if let effect { model.add(effect) }
            if effect == nil { picking = true }
            selected = effect
        } label: { EffectLabel(effect: effect, selected: selected == effect, on: effect.map(model.has) ?? true) }
            .buttonStyle(.plain)
            // Light shows only on a slope, and a photo stays still.
            .disabled(effect == .highlight && !model.lights && !model.has(.highlight) || effect == .motion && model.has(.photo))
            .accessibilityLabel(effect?.title ?? "Color")
            .accessibilityValue(effect.map { model.has($0) ? "On" : "Off" } ?? "")
            .accessibilityAddTraits(selected == effect ? .isSelected : [])
    }
}

private extension WallpaperEditorModel.Effect {
    var title: String {
        switch self {
        case .curve: "Bend"
        case .photo: "Image"
        case .texture: "Texture"
        case .highlight: "Lighting"
        case .motion: "Motion"
        }
    }

    var symbol: String {
        switch self {
        case .curve: "pano"
        case .photo: "photo"
        case .texture: "checkerboard.rectangle"
        case .highlight: "lightbulb"
        case .motion: "wind"
        }
    }
}

private struct EffectLabel: View {
    let effect: WallpaperEditorModel.Effect?
    let selected: Bool
    /// Whether the wallpaper has it. There is always a color.
    let on: Bool

    /// Clear black and white, which the wallpaper shows through.
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: effect?.symbol ?? "paintpalette").font(.system(size: 18))
                .foregroundStyle(selected ? .black.opacity(0.85) : .white.opacity(on ? 1 : 0.6))
                .frame(width: 40, height: 40)
                .background(.white.opacity(selected ? 0.8 : on ? 0.22 : 0.1), in: .circle)
            Text(effect?.title ?? "Color").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(on ? 1 : 0.6)).fixedSize()
        }
        .frame(width: 45)
        .contentShape(Rectangle())
    }
}
