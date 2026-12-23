# Quicksilver Wallpaper

A standalone Mac app (bundle id `com.artifact.quicksilver.wallpaper`) that adds a Quicksilver wallpaper to System Settings › Wallpaper. The app's window is its settings: the colors, a photo and its blend, and the motion (Still, Drift or Hue) with its duration. Quicksilver isn't needed.

- `App/` is the window. Its editor began as a copy of Quicksilver's `WallpaperWindow.swift`.
- `Extension/` is a `com.apple.wallpaper` extension, which WallpaperAgent runs whether or not the app is open.
- `Shared/` is the drawing and the settings, which both use. The settings are in the app group's container; each save posts a Darwin notification and the extension draws again.

The colors and washes come from AlchemyKit's `AlchemyWallpaper`. A photo is always still, and so is everything while Reduce Motion is on.

## Run

    xcodegen generate
    xcodebuild -project QuicksilverWallpaper.xcodeproj -scheme QuicksilverWallpaper -configuration Release -derivedDataPath build build
    open "build/Build/Products/Release/Quicksilver Wallpaper.app"

Then choose Quicksilver in System Settings › Wallpaper. If it isn't listed, quit System Settings and open it again. Logs: `log stream --predicate 'subsystem == "com.artifact.quicksilver.wallpaper"'`.

## Limits

- The extension point and its classes are private API. A macOS update can break them, and App Review Guideline 2.5.1 allows only public APIs, so this can't go to the Mac App Store.
- The private-API plumbing follows Aerial's wallpaper extension, MIT: `Extension/LICENSE-Aerial`.

## Checked on 2026-12-22, macOS 27.2.1

- The extension loads and System Settings lists it with its thumbnail. A change of motion in the window reaches the extension.
- Not checked: choosing it, so it hasn't been seen on a desktop, the Lock Screen or the screen saver; the photo file picker; CPU and GPU use; sleep and wake; more than one display; a Developer ID build and notarization.
