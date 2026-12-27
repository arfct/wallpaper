# Quicksilver Wallpaper

A standalone Mac app (bundle id `com.artifact.quicksilver.wallpaper`) that adds a row of Quicksilver wallpapers to System Settings › Wallpaper: Custom, and the presets Ink, Paper, Clay, Ocean, Fern and Berry. Each has Motion and Duration rows in the pane, and Custom has its colors there too. The app's window sets the Custom tile: the colors, a photo and its blend or a texture in its place, and the motion (Still, Drift or Hue) with its duration. Right-click the Custom tile and choose Customize… to open it. The app has no Dock icon. Quicksilver isn't needed.

- `App/` is the window. Its editor began as a copy of Quicksilver's `WallpaperWindow.swift`.
- `Extension/` is a `com.apple.wallpaper` extension, which WallpaperAgent runs whether or not the app is open.
- `Shared/` is the drawing and the settings, which both use. The settings are in the app group's container; each save posts a Darwin notification and the extension draws again.

The colors and washes come from `../WallpaperKit`. A photo is always still, and so is everything while Reduce Motion is on.

## Run

    xcodegen generate
    xcodebuild -project QuicksilverWallpaper.xcodeproj -scheme QuicksilverWallpaper -configuration Release -derivedDataPath build build
    open "build/Build/Products/Release/Quicksilver Wallpaper.app"

Then choose a tile under Quicksilver in System Settings › Wallpaper. If it isn't listed, quit System Settings and open it again. Logs: `log stream --predicate 'subsystem == "com.artifact.quicksilver.wallpaper"'`.

## Limits

- The extension point and its classes are private API. A macOS update can break them, and App Review Guideline 2.5.1 allows only public APIs, so this can't go to the Mac App Store.
- The private-API plumbing follows Aerial's wallpaper extension, MIT: `Extension/LICENSE-Aerial`.

## Checked on 2026-12-23, macOS 27.2.1

- System Settings lists the tiles. Ink, chosen there, draws on the desktop.
- WallpaperAgent takes the still image of Ink and finishes its export without an exception. The exported picture itself hasn't been looked at.
- Customize…, chosen through accessibility, opens the app in front. A right-click by hand hasn't been tried.
- Not checked: the Lock Screen and the screen saver; the photo file picker; CPU and GPU use; sleep and wake; more than one display; a Developer ID build and notarization.
