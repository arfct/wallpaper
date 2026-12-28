import OSLog
import PhotosUI
import SwiftUI
import WallpaperKit

/// The wallpaper across the display with the editor's sheet over it, in the
/// order of Android's: the preview and the picker, a row for each effect,
/// and the buttons that add them.
/// A tap on the wallpaper puts the sheet away, as a swipe down on it does.
struct PhoneEditor: View {
    @State var model: WallpaperEditorModel
    @State private var open = true
    @State private var choosingFile = false
    @State private var choosingPhoto = false
    @State private var item: PhotosPickerItem?
    @State private var settingUp = false
    @State private var notice: String?
    @State private var working = false
    /// The controls' own height, which the sheet takes.
    @State private var height: CGFloat = 400
    @State private var rows: CGFloat = 0
    /// The safe area at the sheet's foot, which the system adds to the height asked for.
    @State private var under: CGFloat = 0
    /// Light over a pale wallpaper and dark over any other, whichever the phone is in: dark glass over a pale one is a grey.
    @State private var glass = ColorScheme.dark
    /// Whether the shortcut has run to its end once, so is known to be there.
    @AppStorage("shortcutWorks") private var shortcutWorks = false
    @Environment(\.displayScale) private var scale
    @Environment(\.openURL) private var openURL

    private static let log = Logger(subsystem: "com.artifact.wallpaper", category: "phone")

    var body: some View {
        GeometryReader { area in
            let full = CGSize(width: area.size.width + area.safeAreaInsets.leading + area.safeAreaInsets.trailing,
                              height: area.size.height + area.safeAreaInsets.top + area.safeAreaInsets.bottom)
            ZStack(alignment: .top) {
                Button { open.toggle() } label: { Backdrop(model: model).ignoresSafeArea() }
                    .buttonStyle(.plain)
                    .accessibilityLabel(open ? "Hide controls" : "Show controls")
                if let notice {
                    Text(notice).font(.callout).multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))
                        .padding(16)
                        .frame(maxWidth: 480)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .onChange(of: full, initial: true) { PhonePicture.display = PhonePicture.upright(CGSize(width: full.width * scale, height: full.height * scale)) }
            .sheet(isPresented: $open) {
                controls(full, in: area.size)
                    .presentationDetents([.height(height - (fills(full) ? under : 0))])
                    .presentationDragIndicator(.visible)
                    .preferredColorScheme(glass)
                    .presentationBackgroundInteraction(.enabled)
                    .presentationCompactAdaptation(.sheet)
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(open ? .automatic : .hidden)
        .task(id: model.version) { await model.save() }
        .task(id: model.saved) {
            let kept = model.kept
            let light = await Task.detached { PhonePicture.lightness(kept) }.value
            if let light, !Task.isCancelled { glass = light > 0.56 ? .light : .dark }
        }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { withAnimation { notice = nil } }
        }
        .onOpenURL { url in
            guard let outcome = WallpaperShortcut.outcome(url) else { return }
            if outcome == .set { shortcutWorks = true } else { Self.log.error("shortcut: \(url.query() ?? "no reason", privacy: .public)") }
            tell(outcome == .set ? "Wallpaper set" : "The wallpaper wasn't set. Check that the Set Wallpaper shortcut is added and that your current wallpaper is an ordinary photo.")
        }
    }

    private func controls(_ full: CGSize, in area: CGSize) -> some View {
        // All but the preview and the rows. On a phone on its side the preview is shorter, so two rows fit too, and the rest scroll.
        let others: CGFloat = 24 + 44 + 14 + 14 + 14 + 44 + 12
        let tall = min(max(area.height - others - 2 * Touch.button, 110), 200)
        let preview = CGSize(width: max(tall * full.width / full.height, 104), height: tall)
        let photos = PhotoSources(choosingFile: $choosingFile, choosingPhoto: $choosingPhoto)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 2) {
                Spacer(minLength: 8)
                IconMenu("More", symbol: "ellipsis") {
                    Button("Save to Photos", systemImage: "square.and.arrow.down") { save() }
                    Button("Set Up Shortcut", systemImage: "square.2.layers.3d") { settingUp = true }
                }
                Button("Set Wallpaper") { if shortcutWorks { set() } else { settingUp = true } }
                    .buttonStyle(.glassProminent)
                    .disabled(working)
            }
            HStack(spacing: 14) {
                WallpaperPreview(model: model, size: preview)
                ColorPanel(model: model)
            }
            .frame(height: tall)
            if EffectRows.any(model) {
                ScrollViewReader { scroll in
                    ScrollView {
                        // The rows reach past the preview's edges, and the scroll view with them.
                        EffectRows(model: model, photos: photos)
                            .padding(.horizontal, Touch.inset)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rows = $0 }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: effects) { was, now in
                        if let added = now.first(where: { !was.contains($0) }) { scroll.scrollTo(added) }
                    }
                }
                .padding(.horizontal, -Touch.inset)
                .frame(height: min(rows, max(area.height - others - tall, Touch.button)))
            }
            EffectButtons(model: model, photos: photos)
            if let problem = model.problem {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 12)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(.container, edges: fills(full) ? [.horizontal, .bottom] : [])
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { under = $0 }
        .statusBarHidden()
        // On the sheet, because what is under a sheet can't put up another.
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
        .sheet(isPresented: $settingUp) { ShortcutSetup { settingUp = false; set() } }
    }

    /// Whether the controls go to the sheet's edges. A fold's safe area is the display's, and its sheet is already clear of the camera and status bar at the side.
    private func fills(_ full: CGSize) -> Bool { max(full.width, full.height) < min(full.width, full.height) * 1.6 }

    private var effects: [WallpaperEditorModel.Effect] { WallpaperEditorModel.Effect.allCases.filter(model.has) }

    private func tell(_ text: String) { withAnimation { notice = text } }

    /// Runs the shortcut, on what is chosen now.
    private func set() {
        do {
            try WallpaperStore.save(model.kept, photoChanged: true)
            openURL(WallpaperShortcut.run)
        } catch { model.problem = "The settings weren't saved. \(error.localizedDescription)" }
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

/// The wallpaper across the display, which changes under a finger.
private struct Backdrop: View {
    let model: WallpaperEditorModel

    var body: some View { LayerPreview(kept: model.kept, version: model.version).background(.black) }
}

/// How to add the shortcut that sets the wallpaper.
private struct ShortcutSetup: View {
    let set: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Tap Add Shortcut, then tap Add Shortcut again in Shortcuts.")
                    Link(destination: WallpaperShortcut.link) { Label("Add Shortcut", systemImage: "square.2.layers.3d") }
                } header: {
                    Text("iOS doesn't let an app set the wallpaper. A shortcut can, so Artifact Wallpaper comes with one.")
                        .font(.body).foregroundStyle(.primary).textCase(nil).padding(.bottom, 12)
                }
                Section { Text("Check that your current wallpaper is an ordinary photo. Shortcuts can't replace Photo Shuffle, Weather, Astronomy, Color or Emoji wallpapers.") }
                Section {
                    Text("Tap Set Wallpaper to replace the wallpaper on your Lock Screen and Home Screen; iOS asks for permission the first time.")
                    Button("Set Wallpaper", systemImage: "photo.on.rectangle", action: set)
                }
            }
            .navigationTitle("Set Up the Shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } }
        }
    }
}
