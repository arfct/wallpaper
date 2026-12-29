import SwiftUI
import WallpaperKit

/// The effects, and over them the row for the one selected: its kind, how
/// much of it, and what takes it off. Choosing one that is off adds it.
struct EffectControls: View {
    typealias Effect = WallpaperEditorModel.Effect
    @Bindable var model: WallpaperEditorModel
    @Binding var selected: Effect?
    @Binding var picking: Bool
    @Binding var choosingFile: Bool
    @Binding var choosingPhoto: Bool

    private static let row: CGFloat = 44
    private static let gap: CGFloat = 12
    private static let effects: CGFloat = 60
    static func height(rows: Int) -> CGFloat { CGFloat(rows) * row + gap + 1 + gap + effects }

    var body: some View {
        VStack(spacing: Self.gap) {
            VStack(spacing: 0) { settings }.tint(.white)
            Rectangle().fill(.white.opacity(0.25)).frame(height: 1)
            HStack(spacing: 0) {
                button(nil)
                Spacer(minLength: 0)
                photo
                ForEach([Effect.texture, .curve, .highlight], id: \.self) { effect in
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
            row(AmountSlider("Middle color position", Binding { model.spec.bias } set: { model.slide(bias: $0) }, in: ColorWallpaper.biasRange, stops: [0.25, 0.5, 0.75]).disabled(model.second == .solid), name: 76, ends: 2) {
                KindMenu("Gradient", $model.second, WallpaperEditorModel.Second.allCases, \.rawValue)
            } end: {
                HStack(spacing: 0) {
                    icon("Swap Colors", "arrow.up.arrow.down") { model.swap() }.disabled(model.second == .solid)
                    icon("Random Colors", "dice") { model.randomize() }
                }
            }
        case .photo:
            row(AmountSlider("Photo strength", $model.strength, in: 0...1)) {
                KindMenu("Blend", $model.blend, model.blends, \.label) { Section { sources } }
            } end: { remove(.photo) }
        case .texture:
            row(AmountSlider("Texture depth", $model.depth, in: 0...1)) {
                KindMenu("Texture", $model.texture, WallpaperTexture.Kind.allCases, \.label)
            } end: { remove(.texture) }
            row(AmountSlider("Texture size", $model.size, in: WallpaperTexture.sizeRange, stops: [0.5, 1, 1.5, 2])) { Text("Size") } end: { Color.clear }
        case .curve:
            row(AmountSlider(curve: model)) {
                KindMenu("Curve", $model.axis, WallpaperCurve.Axis.allCases.map(Optional.some)) { $0?.label ?? "" }
            } end: { remove(.curve) }
        case .highlight:
            row(AmountSlider("Highlight strength", $model.reflect, in: 0...1)) { Text("Highlight") } end: { remove(.highlight) }
        }
    }

    /// `name` is as wide as its menu, and `ends` is how many buttons are at its end.
    private func row(_ slider: some View, name wide: CGFloat = 108, ends: Int = 1, @ViewBuilder name: () -> some View, @ViewBuilder end: () -> some View) -> some View {
        HStack(spacing: 8) {
            name().lineLimit(1).minimumScaleFactor(0.7).frame(width: wide, alignment: .leading)
            slider
            end().frame(width: 44 * CGFloat(ends))
        }
        .frame(height: Self.row)
    }

    private func icon(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 19)).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
    }

    private func remove(_ effect: Effect) -> some View {
        icon("Remove \(effect.title)", "minus") {
            model.remove(effect)
            selected = nil
        }
    }

    @ViewBuilder private var sources: some View {
        Button("Choose Photo…", systemImage: "photo") { choosingPhoto = true }
        Button("Choose File…", systemImage: "folder") { choosingFile = true }
    }

    /// Opens the menu of sources until there is a photo.
    @ViewBuilder private var photo: some View {
        if model.has(.photo) {
            button(.photo)
        } else {
            Menu { sources } label: { EffectLabel(effect: .photo, selected: false, on: false) }
                .buttonStyle(.plain)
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
            // Light shows only on a slope.
            .disabled(effect == .highlight && !model.lights && !model.has(.highlight))
            .accessibilityLabel(effect?.title ?? "Color")
            .accessibilityValue(effect.map { model.has($0) ? "On" : "Off" } ?? "")
            .accessibilityAddTraits(selected == effect ? .isSelected : [])
    }
}

private extension WallpaperEditorModel.Effect {
    /// What the phone calls it.
    var title: String {
        switch self {
        case .curve: "Bend"
        case .photo: "Image"
        case .texture: "Texture"
        case .highlight: "Lighting"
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
