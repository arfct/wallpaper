import SwiftUI

@main
struct WallpaperApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate

    final class Delegate: NSObject, NSApplicationDelegate {
        /// With no Dock icon, the window has to come forward by itself.
        func applicationDidFinishLaunching(_ notification: Notification) {
            NSApp.activate(ignoringOtherApps: true)
            WallpaperStore.announce()
            Updates.shared.start()
        }
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    }

    var body: some Scene {
        Window("Artifact Wallpaper", id: "wallpaper") {
            WallpaperEditor(model: WallpaperEditorModel(WallpaperStore.load()), shape: shape)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 980, height: 720)
    }

    private var shape: CGFloat { NSScreen.main.map { $0.frame.width / $0.frame.height } ?? 1.6 }
}
