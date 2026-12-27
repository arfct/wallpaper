import OSLog
import PhotosUI
import SwiftUI
import WallpaperKit

/// The wallpaper across the display with the editor's sheet over it, in the
/// order of Android's: the menus, the preview and the picker, the sliders.
/// A tap on the wallpaper puts the sheet away, as a swipe down on it does.
struct PhoneEditor: View {
    @State var model: WallpaperEditorModel
    @State private var open = true
    @State private var choosingFile = false
    @State private var choosingPhoto = false
    @State private var item: PhotosPickerItem?
    /// Whether the shortcut turned out not to be there, so is offered.
    @State private var missing = false
    @State private var notice: String?
    @State private var working = false
    /// The controls' own height, which the sheet takes.
    @State private var height: CGFloat = 400
    @Environment(\.displayScale) private var scale
    @Environment(\.openURL) private var openURL

    private static let gap: CGFloat = 10
    private static let log = Logger(subsystem: "com.artifact.wallpaper", category: "phone")

    var body: some View {
        GeometryReader { area in
            let full = CGSize(width: area.size.width + area.safeAreaInsets.leading + area.safeAreaInsets.trailing,
                              height: area.size.height + area.safeAreaInsets.top + area.safeAreaInsets.bottom)
            ZStack(alignment: .top) {
                Button { open.toggle() } label: { backdrop.ignoresSafeArea() }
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
                    .presentationDetents([.height(height)])
                    .presentationDragIndicator(.visible)
                    .presentationBackgroundInteraction(.enabled)
                    .presentationCompactAdaptation(.sheet)
            }
        }
        .persistentSystemOverlays(open ? .automatic : .hidden)
        .task(id: model.version) { await model.save() }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { withAnimation { notice = nil } }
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

    /// What was last saved, so a drag redraws only the preview until it pauses.
    @State private var shown: LayerPreview?

    private var backdrop: some View {
        ZStack {
            Color.black
            if let shown { shown }
        }
        .onChange(of: model.saved, initial: true) { shown = LayerPreview(kept: model.kept, version: model.version) }
    }

    private func controls(_ full: CGSize, in area: CGSize) -> some View {
        // Shorter on a phone on its side, so the menus and two sliders fit too.
        let tall = min(max(area.height - 240, 110), 200)
        let preview = CGSize(width: max(tall * full.width / full.height, 104), height: tall)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                RandomButton(model: model)
                ImageMenus(model: model, choosingFile: $choosingFile, choosingPhoto: $choosingPhoto)
                Spacer(minLength: 8)
                Button("Save to Photos", systemImage: "square.and.arrow.down") { save() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .disabled(working)
                Button("Set") { set() }
                    .buttonStyle(.glassProminent)
                    .disabled(working)
                    .accessibilityLabel("Set Wallpaper")
            }
            HStack(spacing: 14) {
                VStack(spacing: Self.gap) {
                    WallpaperPreview(model: model, size: preview)
                    TypeMenu(model: model)
                }
                .frame(width: preview.width)
                VStack(spacing: Self.gap) {
                    ColorField(model: model)
                    HueStrip(model: model)
                }
            }
            .frame(height: tall + Self.gap + HueStrip.height)
            EditorSliders(model: model)
            if let problem = model.problem {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 12)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .frame(maxHeight: .infinity, alignment: .top)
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
        .alert("Add the Set Wallpaper Shortcut", isPresented: $missing) {
            Button("Add Shortcut") { openURL(WallpaperShortcut.link) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("iOS lets only Shortcuts set the wallpaper. Add the shortcut once, then come back and tap Set.")
        }
    }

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
