import AboutKit
import OSLog
import PhotosUI
import SwiftUI
import WallpaperKit

/// The wallpaper drawn small in the display's own shape, with Close and Done
/// beside it, and the effects under it with a row for the one selected.
/// The preview can fill the display under them instead. Close shows the wallpaper alone, and a tap brings the editor back.
struct PhoneEditor: View {
    @State var model: WallpaperEditorModel
    @State private var open = true
    /// The effect the row is for; nil is the colors.
    @State private var selected: WallpaperEditorModel.Effect?
    /// Whether the color picker is on the preview.
    @State private var picking = true
    /// Whether the preview fills the display, with the controls over it.
    @State private var full = false
    /// Whether the preview is of the screen the app isn't on, on a device with two.
    @State private var other = false
    @State private var display = Display()
    @State private var choosingFile = false
    @State private var choosingPhoto = false
    @State private var item: PhotosPickerItem?
    /// Whether the shortcut turned out not to be there, so is offered.
    @State private var missing = false
    @State private var about = false
    @State private var notice: String?
    @State private var working = false
    @Environment(\.displayScale) private var scale
    @Environment(\.openURL) private var openURL

    private static let log = Logger(subsystem: "com.artifact.wallpaper", category: "phone")

    var body: some View {
        ZStack(alignment: .top) {
            // Overlaid, because a part wider than the safe area would widen a stack.
            DisplayReader(display: $display)
                .background(.black)
                .overlay(alignment: .topLeading) {
                    if !open {
                        Button { open = true } label: { WholePicture(model: model, kept: model.kept, size: display.size, picture: Screens.picture(covering: display.size, in: display.size)) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Show controls")
                    } else if display.size.width > 0 {
                        ZStack(alignment: .topLeading) { editor(EditorLayout(display, rows: selected == .texture ? 2 : 1, full: full, other: other ? Screens.other(display.size) : nil)) }
                            .containerShape(UnevenRoundedRectangle(cornerRadii: display.radii, style: .continuous))
                    }
                }
                .ignoresSafeArea()
            if let notice {
                Text(notice).font(.callout).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    .padding(16)
                    .frame(maxWidth: 480)
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: selected)
        .animation(.snappy, value: open)
        .animation(.snappy, value: picking)
        .animation(.snappy, value: full)
        .animation(.snappy, value: other)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(open ? .automatic : .hidden)
        .onChange(of: display.size) { was, size in
            let largest = Screens.largest(size)
            PhonePicture.display = PhonePicture.upright(CGSize(width: largest.width * scale, height: largest.height * scale))
            // The app moved to the other screen.
            if Screens.current(was) != Screens.current(size) { other = false }
        }
        .task(id: model.version) { await model.save() }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { withAnimation { notice = nil } }
        }
        .onChange(of: model.problem) { _, problem in
            guard let problem else { return }
            tell(problem)
            model.problem = nil
        }
        .pictureImporter(isPresented: $choosingFile, model: model)
        .photosPicker(isPresented: $choosingPhoto, selection: $item, matching: .images)
        .onChange(of: item) { _, next in
            guard let next else { return }
            item = nil
            Task {
                do {
                    guard let data = try await next.loadTransferable(type: Data.self) else { return }
                    model.load(data)
                } catch { model.problem = error.localizedDescription }
            }
        }
        .onChange(of: model.photoVersion) { if model.has(.photo) { selected = .photo } }
        .alert("Add the Set Wallpaper Shortcut", isPresented: $missing) {
            Button("Add Shortcut") { openURL(WallpaperShortcut.link) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("iOS lets only Shortcuts set the wallpaper. Add the shortcut once, then come back and tap Set Wallpaper.")
        }
        .sheet(isPresented: $about) {
            AboutView(name: "Artifact Wallpaper", site: URL(string: "https://wallpaper.fyi")!, support: "support@artifact.com", privacy: URL(string: "https://artifact.com/privacy?Artifact+Wallpaper")!, appStoreID: 6853150773)
        }
        .onOpenURL { url in
            switch WallpaperShortcut.outcome(url) {
            case .set: tell("Wallpaper set")
            case .missing:
                open = true
                missing = true
            case .failed:
                Self.log.error("shortcut: \(url.query() ?? "no reason", privacy: .public)")
                tell("The wallpaper wasn't set. Shortcuts can only replace an ordinary photo, not Photo Shuffle, Weather, Astronomy, Color or Emoji.")
            case nil: break
            }
        }
    }

    @ViewBuilder private func editor(_ layout: EditorLayout) -> some View {
        preview(layout).offset(x: layout.preview.minX, y: layout.preview.minY)
        if full {
            // Placed by padding, which its corners are measured from; an offset isn't seen by them.
            Color.clear
                .glassEffect(.regular, in: ConcentricRectangle(uniformLeadingCorners: .concentric(minimum: .fixed(layout.least)), uniformTrailingCorners: .concentric(minimum: .fixed(layout.least))))
                .frame(width: layout.sheet.width, height: layout.sheet.height)
                .padding(.leading, layout.sheet.minX).padding(.top, layout.sheet.minY)
                .transition(.opacity)
        }
        buttons.offset(x: layout.buttons.x, y: layout.buttons.y)
        EffectControls(model: model, selected: $selected, picking: $picking, choosingFile: $choosingFile, choosingPhoto: $choosingPhoto)
            .frame(width: layout.controls.width, height: layout.controls.height)
            .offset(x: layout.controls.minX, y: layout.controls.minY)
    }

    private func preview(_ layout: EditorLayout) -> some View {
        let size = layout.preview.size
        let picture = Screens.picture(covering: size, in: display.size)
        let inset: CGFloat = 32
        let panel = CGSize(width: min(216, size.width - 58 - 11), height: min(216, layout.foot - 12))
        let dot = switch model.stop {
        case .top: model.second == .auto ? size.height / 2 : layout.dots.top
        case .middle: layout.middles.lowerBound + model.spec.bias * (layout.middles.upperBound - layout.middles.lowerBound)
        case .bottom: layout.dots.bottom
        }
        return WallpaperPreview(model: model, size: size, picture: picture, shape: layout.shape, dots: selected == nil, inset: inset, ends: layout.dots, middles: layout.middles, picking: $picking)
            .overlay { if let selected { PreviewTouch(model: model, effect: selected, size: size, picture: picture) } }
            .overlay(alignment: .topLeading) {
                if selected == nil, picking {
                    ColorPanel(model: model)
                        .padding(8)
                        .frame(width: panel.width, height: panel.height)
                        .background(.regularMaterial, in: .rect(cornerRadius: 18, style: .continuous))
                        .environment(\.colorScheme, .light)
                        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                        .offset(x: 58, y: min(max(dot - panel.height / 2, 30), max(layout.foot - panel.height, 12)))
                        .animation(.snappy, value: model.stop)
                        .transition(.opacity)
                }
            }
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button { open = false } label: { RoundLabel(symbol: "xmark") }
                .accessibilityLabel("Close")
            Button { set() } label: { RoundLabel(symbol: "checkmark", tint: .blue) }
                .accessibilityLabel("Set Wallpaper")
                // The checkmark symbol says it is selected.
                .accessibilityRemoveTraits(.isSelected)
                .disabled(working)
            Button { save() } label: { RoundLabel(symbol: "square.and.arrow.down") }
                .accessibilityLabel("Save to Photos")
                .disabled(working)
            if let next = other ? Screens.current(display.size) : Screens.other(display.size) {
                Button {
                    other.toggle()
                    // Only the screen the app is on can be filled.
                    if other { full = false }
                } label: { RoundLabel(symbol: "iphone.duo") }
                    .accessibilityLabel("Show \(next.name)")
            }
            Button {
                full.toggle()
                if full { other = false }
            } label: { RoundLabel(symbol: full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                .accessibilityLabel(full ? "Inset preview" : "Full screen preview")
            Menu {
                Button("About", systemImage: "info.circle") { about = true }
            } label: { RoundLabel(symbol: "ellipsis") }
                .accessibilityLabel("More")
        }
        .buttonStyle(.plain)
    }

    private func tell(_ text: String) { withAnimation { notice = text } }

    /// Runs the shortcut, on what is chosen now.
    private func set() {
        Task {
            do {
                try await model.saveNow()
                openURL(WallpaperShortcut.run)
            } catch { model.problem = "The settings weren't saved. \(error.localizedDescription)" }
        }
    }

    private func save() {
        working = true
        Task {
            defer { working = false }
            do {
                try await PhonePicture.save(model.kept)
                tell("Saved to Photos. To use it, open it in Photos, tap Share, then tap Use as Wallpaper.")
            } catch PhonePicture.Failure.notAllowed {
                tell("To save wallpapers, allow Artifact Wallpaper to add photos in Settings > Privacy & Security > Photos.")
            } catch {
                Self.log.error("save: \(error, privacy: .public)")
                tell("The wallpaper wasn't saved.")
            }
        }
    }
}

/// The wallpaper across `size`, cut from a `picture` that covers it.
private struct WholePicture: View {
    let model: WallpaperEditorModel
    let kept: WallpaperStore.Kept
    let size: CGSize
    let picture: CGSize

    var body: some View {
        LayerPreview(kept: kept, version: model.version)
            .frame(width: picture.width, height: picture.height)
            .frame(width: size.width, height: size.height)
            .clipped()
            .contentShape(Rectangle())
    }
}

/// One of the round buttons beside the preview.
private struct RoundLabel: View {
    let symbol: String
    var tint: Color?

    var body: some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(.white)
            .frame(width: EditorLayout.button, height: EditorLayout.button)
            .contentShape(Circle())
            .glassEffect(.regular.tint(tint).interactive(), in: .circle)
    }
}
