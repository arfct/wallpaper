import SwiftUI
import UIKit

/// A picture for the share sheet, by its file, which gives it a name.
struct SharedPicture: Identifiable {
    let file: URL
    var id: URL { file }

    @concurrent static func make(_ kept: WallpaperStore.Kept) async throws -> SharedPicture {
        let file = URL.temporaryDirectory.appending(path: "Artifact Wallpaper.png")
        try await PhonePicture.png(kept).write(to: file, options: .atomic)
        return SharedPicture(file: file)
    }
}

/// The system's share sheet. A clip can't add to Photos, so it has no Save Image: iOS offers that only to an app that says why it adds photos.
struct ShareSheet: UIViewControllerRepresentable {
    let picture: SharedPicture
    /// Called once it is done, with whether the picture went anywhere.
    let done: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: [picture.file], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, completed, _, _ in done(completed) }
        return sheet
    }

    func updateUIViewController(_ sheet: UIActivityViewController, context: Context) {}
}
