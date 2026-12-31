import SwiftUI

@main
struct PhoneApp: App {
    #if !APPCLIP
    init() { WallpaperStore.takeClips() }
    #endif

    var body: some Scene {
        WindowGroup { PhoneEditor(model: WallpaperEditorModel(kept)) }
    }

    /// A picture on this phone's wallpaper can't move, so the editor doesn't either.
    private var kept: WallpaperStore.Kept {
        var kept = WallpaperStore.load()
        kept.motion = .still
        return kept
    }
}
