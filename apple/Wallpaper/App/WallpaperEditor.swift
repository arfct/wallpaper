import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WallpaperKit

/// The editor: the wallpaper in the display's shape with its colors as dots
/// on it and the picker for the dot chosen beside it, under the menus and
/// over the sliders, as Android's sheet has them.
struct WallpaperEditor: View {
    @State var model: WallpaperEditorModel
    let shape: CGFloat
    @State private var choosing = false

    /// The preview's and the field's.
    private static let height: CGFloat = 220
    private static let gap: CGFloat = 10
    private var previewSize: CGSize { CGSize(width: min(max(Self.height * shape, 124), 520), height: Self.height) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 4) {
                ImageMenus(model: model, choosing: $choosing)
                motionMenu
            }
            HStack(spacing: 16) {
                VStack(spacing: Self.gap) {
                    WallpaperPreview(model: model, size: previewSize)
                    TypeMenu(model: model)
                }
                .frame(width: previewSize.width)
                VStack(spacing: Self.gap) {
                    ColorField(model: model)
                    HueStrip(model: model)
                }
                .frame(width: 260)
            }
            .frame(height: Self.height + Self.gap + HueStrip.height)
            EditorSliders(model: model)
            if let problem = model.problem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Text("Choose Artifact Wallpaper in System Settings to show it. Changes here then appear on the desktop.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
                Button("Open Wallpaper Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!)
                }
            }
        }
        .frame(width: previewSize.width + 16 + 260)
        .padding(20)
        .fixedSize()
        .task(id: model.version) { await model.save() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                model.load(try Data(contentsOf: url))
            } catch { model.problem = error.localizedDescription }
        }
    }

    private var motionMenu: some View {
        IconMenu("Motion: \(model.motion.label)", symbol: "wand.and.stars") {
            if model.photo != nil {
                Text("A photo stays still.")
            } else {
                Picker("Motion", selection: $model.motion) { ForEach(WallpaperStore.Motion.allCases, id: \.self) { Text($0.label) } }
                    .pickerStyle(.inline).labelsHidden()
            }
        }
    }
}
