import SwiftUI

/// Where a preview and what is on it are.
struct PreviewPlace {
    let size: CGSize
    /// The size of the wallpaper, of which the preview shows the middle.
    let picture: CGSize
    let shape: UnevenRoundedRectangle
    /// Where the end colors' dots are down the preview, to their centers.
    let dots: (top: CGFloat, bottom: CGFloat)
    /// Where the middle color's dot goes.
    let middles: ClosedRange<CGFloat>
    /// The lowest the picker goes.
    let foot: CGFloat
}

/// The wallpaper drawn small, with the picker beside the dot of the color
/// chosen, or what a drag changes of the effect selected.
struct EditorPreview: View {
    let model: WallpaperEditorModel
    let place: PreviewPlace
    let selected: WallpaperEditorModel.Effect?
    @Binding var picking: Bool

    var body: some View {
        let (size, foot) = (place.size, place.foot)
        let panel = CGSize(width: min(216, size.width - 58 - 11), height: min(216, foot - 12))
        let dot = switch model.stop {
        case .top: model.second == .auto ? size.height / 2 : place.dots.top
        case .middle: place.middles.lowerBound + model.spec.bias * (place.middles.upperBound - place.middles.lowerBound)
        case .bottom: place.dots.bottom
        }
        WallpaperPreview(model: model, size: size, picture: place.picture, shape: place.shape, dots: selected == nil, ends: place.dots, middles: place.middles, picking: $picking)
            .overlay { if let selected, model.has(selected) { PreviewTouch(model: model, effect: selected, size: size, picture: place.picture) } }
            .overlay(alignment: .topLeading) {
                if selected == nil, picking {
                    ColorPanel(model: model)
                        .padding(8)
                        .frame(width: panel.width, height: panel.height)
                        .background(.regularMaterial, in: .rect(cornerRadius: 18, style: .continuous))
                        .environment(\.colorScheme, .light)
                        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                        .offset(x: 58, y: min(max(dot - panel.height / 2, 30), max(foot - panel.height, 12)))
                        .animation(.snappy, value: model.stop)
                        .transition(.opacity)
                }
            }
    }
}

/// One of the round buttons beside the preview.
struct RoundLabel: View {
    static let size: CGFloat = 48
    let symbol: String
    var tint: Color?

    var body: some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(.white)
            .frame(width: Self.size, height: Self.size)
            .contentShape(Circle())
            .glassEffect(.regular.tint(tint).interactive(), in: .circle)
    }
}

extension WallpaperEditorModel {
    /// The wallpaper a new install has, saved in the place of the one there is.
    static func reset() -> WallpaperEditorModel { replacing(.init()) }

    /// An editor of `kept`, saved at once.
    static func replacing(_ kept: WallpaperStore.Kept) -> WallpaperEditorModel {
        let model = WallpaperEditorModel(kept)
        Task {
            do { try await model.saveNow() } catch { model.problem = "The settings weren't saved. \(error.localizedDescription)" }
        }
        return model
    }
}

extension View {
    /// Asks before a reset, which can't be undone.
    func resets(_ asking: Binding<Bool>, _ reset: @escaping () -> Void) -> some View {
        alert("Reset Wallpaper?", isPresented: asking) {
            Button("Reset", role: .destructive, action: reset)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The colors, image and effects go back to how they started.")
        }
    }

    /// Says `notice` at the top for a while.
    func saying(_ notice: Binding<String?>) -> some View {
        overlay(alignment: .top) {
            if let text = notice.wrappedValue {
                Text(text).font(.callout).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    .padding(16)
                    .frame(maxWidth: 480)
                    .transition(.opacity)
            }
        }
        .animation(.default, value: notice.wrappedValue)
        .task(id: notice.wrappedValue) {
            guard notice.wrappedValue != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { notice.wrappedValue = nil }
        }
    }
}
