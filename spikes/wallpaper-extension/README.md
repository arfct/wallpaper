# Wallpaper extension

Question: does macOS load a third-party `com.apple.wallpaper` extension that lacks Apple's private entitlement, and can it draw an animated Quicksilver gradient?

Tested on 2026-12-22, macOS 27.2.1 (26B131), System Integrity Protection on, signed with an Apple Development certificate.

## Verdict: PARTIAL

### What worked

- macOS registers the extension. `pluginkit -m -A -v -p com.apple.wallpaper` lists it.
- WallpaperAgent launches it in the app sandbox, connects, and takes its settings.
- All 15 private XPC classes it names exist on this version.
- System Settings > Wallpaper shows a Quicksilver group with its gradient thumbnail.

### Not tested

- Selecting it, so the animation has not been seen on a desktop, the Lock Screen or the screen saver.
- CPU and GPU use, sleep and wake, and more than one display.
- A Developer ID build, notarization, and any other Mac.

### Limits

- The extension point and its classes are private API. A macOS update can break them, and App Review Guideline 2.5.1 allows only public APIs.

## Run

    xcodegen generate
    xcodebuild -project WallpaperSpike.xcodeproj -scheme QuicksilverWallpaperSpike -configuration Release -derivedDataPath build build
    open build/Build/Products/Release/QuicksilverWallpaperSpike.app

Then open System Settings > Wallpaper. Logs: `log stream --predicate 'subsystem == "com.artifact.quicksilver.spike"'`.

The private-API plumbing follows Aerial's wallpaper extension, MIT: `Extension/LICENSE-Aerial`.
