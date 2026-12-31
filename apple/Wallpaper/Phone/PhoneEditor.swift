#if APPCLIP
import StoreKit
#else
import AboutKit
#endif
import OSLog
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
    #if APPCLIP
    /// Whether the full app is offered.
    @State private var offering = false
    @State private var sharing: SharedPicture?
    #else
    /// Whether the shortcut turned out not to be there, so is offered.
    @State private var missing = false
    @State private var about = false
    /// The wallpaper in a link, until the person says whether it takes the place of theirs.
    @State private var linked: ColorWallpaper.Spec?
    #endif
    @State private var notice: String?
    @State private var working = false
    @Environment(\.displayScale) private var scale
    @Environment(\.openURL) private var openURL

    private static let log = Logger(subsystem: "com.artifact.wallpaper", category: "phone")

    var body: some View {
        // Overlaid, because a part wider than the safe area would widen a stack.
        DisplayReader(display: $display)
            .background(.black)
            .overlay(alignment: .topLeading) {
                if !open {
                    Button { open = true } label: { WholePicture(model: model, kept: model.kept, size: display.size, picture: Screens.picture(covering: display.size, in: display.size)) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show controls")
                } else if display.size.width > 0 {
                    ZStack(alignment: .topLeading) { editor(EditorLayout(display, rows: EffectControls.rows(selected, model), full: full, other: other ? Screens.other(display.size) : nil)) }
                        .containerShape(UnevenRoundedRectangle(cornerRadii: display.radii, style: .continuous))
                }
            }
            .ignoresSafeArea()
            .saying($notice)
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
            .onChange(of: model.problem) { _, problem in
                guard let problem else { return }
                tell(problem)
                model.problem = nil
            }
            .picturePickers(file: $choosingFile, photo: $choosingPhoto, model: model)
            .onChange(of: model.photoVersion) { if model.has(.photo) { selected = .photo } }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL { follow(url) }
            }
            .task { if let url = WallpaperLink.debug { follow(url) } }
            #if APPCLIP
            .appStoreOverlay(isPresented: $offering) { SKOverlay.AppClipConfiguration(position: .bottom) }
            .sheet(item: $sharing) { picture in
                ShareSheet(picture: picture) { shared in
                    sharing = nil
                    if shared { offering = true }
                }
                .presentationDetents([.medium, .large])
            }
            #else
            .alert("Replace Your Wallpaper?", isPresented: Binding { linked != nil } set: { if !$0 { linked = nil } }, presenting: linked) { spec in
                Button("Replace", role: .destructive) { open(spec) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The wallpaper in this link takes the place of the one you're editing.")
            }
            .alert("Add the Apply Wallpaper Shortcut", isPresented: $missing) {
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
                case .set:
                    tell("Wallpaper set")
                    Task {
                        do { try await GivenPicture.share() } catch { Self.log.error("share: \(error, privacy: .public)") }
                    }
                case .missing:
                    open = true
                    missing = true
                case .failed:
                    Self.log.error("shortcut: \(url.query() ?? "no reason", privacy: .public)")
                    tell("The wallpaper wasn't set. Shortcuts can only replace an ordinary photo, not Photo Shuffle, Weather, Astronomy, Color or Emoji.")
                case nil: break
                }
            }
            #endif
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
        return EditorPreview(model: model, place: PreviewPlace(size: size, picture: Screens.picture(covering: size, in: display.size), shape: layout.shape, dots: layout.dots, middles: layout.middles, foot: layout.foot), selected: selected, picking: $picking)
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
            #if APPCLIP
            Button { share() } label: { RoundLabel(symbol: "square.and.arrow.up") }
                .accessibilityLabel("Share")
                .disabled(working)
            #else
            Button { save() } label: { RoundLabel(symbol: "square.and.arrow.down") }
                .accessibilityLabel("Save to Photos")
                .disabled(working)
            #endif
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
            #if !APPCLIP
            Menu {
                Button("About", systemImage: "info.circle") { about = true }
            } label: { RoundLabel(symbol: "ellipsis") }
                .accessibilityLabel("More")
            #endif
        }
        .buttonStyle(.plain)
    }

    private func tell(_ text: String) { notice = text }

    /// Opens a link's wallpaper with the editor over it.
    private func open(_ spec: ColorWallpaper.Spec) {
        model = WallpaperEditorModel(.init(spec: spec, motion: .still))
        (open, selected) = (true, nil)
        Task {
            do { try await model.saveNow() } catch { model.problem = "The settings weren't saved. \(error.localizedDescription)" }
        }
    }

    #if APPCLIP
    private func follow(_ url: URL) {
        if let spec = WallpaperLink.opening(url) { open(spec) }
    }

    /// Only the full app can set the wallpaper. It opens with this one.
    private func set() {
        Task {
            do {
                try await model.saveNow()
                tell("Get the app to set this wallpaper or save it to Photos. It opens with the one you made here.")
                offering = true
            } catch { model.problem = "The settings weren't saved. \(error.localizedDescription)" }
        }
    }

    private func share() {
        working = true
        Task {
            defer { working = false }
            do { sharing = try await SharedPicture.make(model.kept) } catch {
                Self.log.error("share: \(error, privacy: .public)")
                tell("The wallpaper wasn't drawn.")
            }
        }
    }
    #else
    private func follow(_ url: URL) { linked = WallpaperLink.read(url) }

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
    #endif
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
