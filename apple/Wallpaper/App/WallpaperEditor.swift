import AppKit
import SwiftUI

/// The iPad's and web's editor in a window: the wallpaper in the display's
/// shape, with round buttons beside it, and the effects under it with a row
/// for the one selected. The preview can fill the window under them instead.
struct WallpaperEditor: View {
    @State var model: WallpaperEditorModel
    /// The display's width over its height.
    let shape: CGFloat
    /// The effect the row is for; nil is the colors.
    @State private var selected: WallpaperEditorModel.Effect?
    @State private var picking = true
    @State private var full = false
    @State private var choosingFile = false
    @State private var choosingPhoto = false
    @State private var notice: String?
    @State private var resetting = false

    static let least = CGSize(width: 680, height: 560)

    var body: some View {
        GeometryReader { area in
            ZStack(alignment: .topLeading) { editor(EditorLayout(area.size, shape: shape, rows: EffectControls.rows(selected, model), full: full)) }
        }
        .background(.black)
        .ignoresSafeArea()
        .frame(minWidth: Self.least.width, minHeight: Self.least.height)
        .saying($notice)
        .animation(.snappy, value: selected)
        .animation(.snappy, value: picking)
        .animation(.snappy, value: full)
        .preferredColorScheme(.dark)
        .resets($resetting) {
            model = .reset()
            selected = nil
        }
        .task(id: model.version) { await model.save() }
        .onChange(of: model.problem) { _, problem in
            guard let problem else { return }
            notice = problem
            model.problem = nil
        }
        .picturePickers(file: $choosingFile, photo: $choosingPhoto, model: model)
        .onChange(of: model.photoVersion) { if model.has(.photo) { selected = .photo } }
    }

    @ViewBuilder private func editor(_ layout: EditorLayout) -> some View {
        EditorPreview(model: model, place: layout.place, selected: selected, picking: $picking)
            .modifier(WheelZoom(model: model, effect: selected, place: layout.place))
            .offset(x: layout.preview.x, y: layout.preview.y)
        if full {
            Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 28))
                .frame(width: layout.sheet.width, height: layout.sheet.height)
                .offset(x: layout.sheet.minX, y: layout.sheet.minY)
                .transition(.opacity)
        }
        buttons.offset(x: layout.buttons.x, y: layout.buttons.y)
        EffectControls(model: model, selected: $selected, picking: $picking, choosingFile: $choosingFile, choosingPhoto: $choosingPhoto)
            .frame(width: layout.controls.width, height: layout.controls.height)
            .offset(x: layout.controls.minX, y: layout.controls.minY)
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button {
                notice = "Choose Artifact Wallpaper in System Settings. Changes here then appear on the desktop."
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!)
            } label: { RoundLabel(symbol: "checkmark", tint: .blue) }
                .help("Set in System Settings")
                .accessibilityLabel("Set in System Settings")
                .accessibilityRemoveTraits(.isSelected)
            Menu {
                Picker("Appearance", selection: $model.side) { ForEach(WallpaperEditorModel.Side.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.inline).labelsHidden()
                if model.side == .dark {
                    Picker("Dark Colors", selection: $model.darkColors) { ForEach(WallpaperEditorModel.DarkColors.allCases, id: \.self) { Text($0.rawValue) } }
                        .pickerStyle(.inline)
                }
            } label: { RoundLabel(symbol: model.side == .dark ? "moon" : "sun.max") }
                .help("Appearance: \(model.side.rawValue)")
                .accessibilityLabel("Appearance: \(model.side.rawValue)")
            Button { full.toggle() } label: { RoundLabel(symbol: full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                .help(full ? "Inset preview" : "Fill the window")
                .accessibilityLabel(full ? "Inset preview" : "Fill the window")
            Menu {
                Button("Reset Wallpaper…") { resetting = true }
                Divider()
                UpdatesItems()
                Button("About Artifact Wallpaper") { NSApp.orderFrontStandardAboutPanel() }
            } label: { RoundLabel(symbol: "ellipsis") }
                .help("More")
                .accessibilityLabel("More")
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    }
}

/// Where the editor's parts are in a window, as the web has them in a wide one.
private struct EditorLayout {
    let place: PreviewPlace
    let preview: CGPoint
    let buttons: CGPoint
    let controls: CGRect
    /// Under the controls, on a full preview.
    let sheet: CGRect

    init(_ size: CGSize, shape: CGFloat, rows: Int, full: Bool) {
        let (edge, top): (CGFloat, CGFloat) = (24, 32)
        let height = EffectControls.height(rows: rows)
        let foot = size.height - height - 28
        // As much room at the left as the buttons have at the right.
        let room = CGSize(width: size.width - 2 * (edge + RoundLabel.size + 20), height: foot - 20 - top)
        let across = min(room.width, room.height * shape)
        let drawn = full ? size : CGSize(width: across, height: across / shape)
        let wide = max(drawn.width, drawn.height * shape)
        preview = full ? .zero : CGPoint(x: (size.width - drawn.width) / 2, y: top + (room.height - drawn.height) / 2)
        let radius: CGFloat = full ? 0 : 10
        // The window's buttons are over a full one.
        let dots = full ? (top: top + 30, bottom: size.height - 44) : (top: 44, bottom: drawn.height - 44)
        place = PreviewPlace(size: drawn, picture: CGSize(width: wide, height: wide / shape),
                             shape: .init(cornerRadii: .init(topLeading: radius, bottomLeading: radius, bottomTrailing: radius, topTrailing: radius), style: .continuous),
                             dots: dots, middles: full ? dots.top...dots.bottom : 0...drawn.height, foot: full ? foot - 28 : drawn.height - 12)
        buttons = CGPoint(x: full ? size.width - edge - RoundLabel.size : preview.x + drawn.width + 20, y: full ? top : preview.y)
        let width = min(480, size.width - 2 * edge)
        controls = CGRect(x: (size.width - width) / 2, y: foot, width: width, height: height)
        sheet = controls.insetBy(dx: -20, dy: -16)
    }
}

/// A mouse's wheel changes what a trackpad's pinch does: a texture's size, or the photo's.
private struct WheelZoom: ViewModifier {
    let model: WallpaperEditorModel
    let effect: WallpaperEditorModel.Effect?
    let place: PreviewPlace
    @State private var pointer: CGPoint?
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onContinuousHover { phase in
                if case .active(let at) = phase { pointer = at } else { pointer = nil }
            }
            .onChange(of: pointer != nil && (effect == .texture || effect == .photo) && effect.map(model.has) == true, initial: true) { _, on in
                stop()
                if on { monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { turned($0) ? nil : $0 } }
            }
            .onDisappear(perform: stop)
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func turned(_ event: NSEvent) -> Bool {
        guard let pointer else { return false }
        let times = exp(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 16) * 0.0015)
        if effect == .texture {
            model.size *= times
        } else {
            let (size, picture) = (place.size, place.picture)
            model.pinch(photoFrom: model.photoPlace, by: times, at: CGPoint(x: pointer.x + (picture.width - size.width) / 2, y: pointer.y + (picture.height - size.height) / 2), in: picture)
        }
        return true
    }
}
