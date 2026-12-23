import SwiftUI

@main
struct WallpaperApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate

    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    }

    var body: some Scene {
        Window("Quicksilver Wallpaper", id: "wallpaper") {
            WallpaperEditor(model: WallpaperEditorModel(WallpaperStore.load()), shape: shape)
        }
        .windowResizability(.contentSize)
    }

    private var shape: CGFloat { NSScreen.main.map { $0.frame.width / $0.frame.height } ?? 1.6 }
}
