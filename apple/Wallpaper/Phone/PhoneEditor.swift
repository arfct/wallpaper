import OSLog
import PhotosUI
import SwiftUI
import WallpaperKit

/// The wallpaper across the display with the editor's sheet over it, in the
/// order of Android's: the menus, the preview and the picker, the sliders.
/// A tap on the wallpaper puts the sheet away.
struct PhoneEditor: View {
    @State var model: WallpaperEditorModel
    @State private var open = true
    @State private var choosing = false
    @State private var item: PhotosPickerItem?
    @State private var settingUp = false
    @State private var notice: String?
    @State private var working = false
    /// Whether the shortcut has run to its end once, so is known to be there.
    @AppStorage("shortcutWorks") private var shortcutWorks = false
    @Environment(\.displayScale) private var scale
    @Environment(\.openURL) private var openURL

    private static let gap: CGFloat = 10
    private static let log = Logger(subsystem: "com.artifact.wallpaper", category: "phone")

    var body: some View {
        GeometryReader { area in
            let full = CGSize(width: area.size.width + area.safeAreaInsets.leading + area.safeAreaInsets.trailing,
                              height: area.size.height + area.safeAreaInsets.top + area.safeAreaInsets.bottom)
            ZStack(alignment: .bottom) {
                Button { withAnimation(.snappy) { open.toggle() } } label: { backdrop.ignoresSafeArea() }
                    .buttonStyle(.plain)
                    .accessibilityLabel(open ? "Hide controls" : "Show controls")
                VStack(spacing: 12) {
                    if let notice {
                        Text(notice).font(.callout).multilineTextAlignment(.center)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .glassEffect(.regular, in: .rect(cornerRadius: 22))
                            .transition(.opacity)
                    }
                    if open {
                        sheet(full, in: area.size)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: full, initial: true) { PhonePicture.display = PhonePicture.upright(CGSize(width: full.width * scale, height: full.height * scale)) }
        }
        .persistentSystemOverlays(open ? .automatic : .hidden)
        .task(id: model.version) { await model.save() }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { withAnimation { notice = nil } }
        }
        .photosPicker(isPresented: $choosing, selection: $item, matching: .images)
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
        .onOpenURL { url in
            guard let outcome = WallpaperShortcut.outcome(url) else { return }
            if outcome == .set { shortcutWorks = true } else { Self.log.error("shortcut: \(url.query() ?? "no reason", privacy: .public)") }
            tell(outcome == .set ? "Wallpaper set" : "The wallpaper wasn't set. Check that the Artifact Wallpaper shortcut is added and that your current wallpaper is an ordinary photo.")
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

    private func sheet(_ full: CGSize, in area: CGSize) -> some View {
        // Shorter on a phone on its side, so the menus and two sliders fit too.
        let height = min(max(area.height - 240, 110), 200)
        let preview = CGSize(width: max(height * full.width / full.height, 104), height: height)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 2) {
                ImageMenus(model: model, choosing: $choosing)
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
            .frame(height: height + Self.gap + HueStrip.height)
            EditorSliders(model: model)
            if let problem = model.problem {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: min(area.width - 16, full.width > full.height ? 600 : 460))
        .glassEffect(.regular, in: .rect(cornerRadius: 34))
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

/// How to add the shortcut that sets the wallpaper.
private struct ShortcutSetup: View {
    let set: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Tap Add Shortcut, choose Shortcuts in the share sheet, then tap Add Shortcut again.")
                    ShareLink(item: WallpaperShortcut.file) { Label("Add Shortcut", systemImage: "square.2.layers.3d") }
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
