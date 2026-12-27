# Artifact Wallpaper

Wallpapers made of color, gradients, textures they light, and washed photos, for Android, iPhone, iPad and the Mac.

- `android/wallpaper-core`: the colors, washes and motion, in plain Kotlin.
- `android/wallpaperkit`: the live wallpaper, what it keeps, and the sheet that edits it.
- `android/app`: the standalone Android app, `com.artifact.wallpaper`.
- `apple/WallpaperKit`: the Swift port of the colors, textures and washes.
- `apple/Wallpaper`: the Mac app and its wallpaper extension, and the iPhone and iPad app ([README](apple/Wallpaper/README.md)).
- `tools/textures.py`: takes Damask's outlines, Linen's threads and Mosaic's shades from their pictures, and writes them into both kits.
- `tools/shortcut.py`: builds and signs the shortcut the iPhone app carries.
- `docs/plans`: why it is as it is.

The Kotlin and the Swift draw the same picture. `android/wallpaper-core/src/test/resources/golden.json` holds both to it; after changing the drawing, write it again with `WALLPAPER_FIXTURE_WRITE=1 ./gradlew :wallpaper-core:test`.

## Build

    cd android && ./gradlew :app:assembleDebug :wallpaper-core:test
    cd apple/WallpaperKit && swift test

Android needs JDK 21 and the SDK's platform 37.

## Textures

Every texture is drawn from shapes by `WallpaperSurface`, in the Kotlin and the Swift. To add one, draw it in both, add it to both `WallpaperTexture.Kind`s, then write the fixture again. A texture's key is kept with the wallpaper, so it can't be renamed later.

## Embedding

Quicksilver for Android embeds `wallpaper-core` and `wallpaperkit`. An app that does the same:

1. Includes both modules under those names. Their dependencies come from the app's own version catalog, with the names in `android/gradle/libs.versions.toml`.
2. Subclasses `OwnWallpaperService` and declares the subclass in its manifest, as `android/app` does. Android remembers a set wallpaper by that class's name, so it can't be renamed later.
3. Calls `OwnWallpaper.install(Host(...))` in `Application.onCreate`.
4. Keeps a `WallpaperEditor`, gives its activity a `WallpaperPhotoPicker`, and composes `WallpaperSheet(editor)`, in a sheet of its own if it has one.

`OwnWallpaper.load` gives the app the wallpaper's pixels, and `OwnWallpaper.key` a name for syncing it.

Changes to the wallpaper are made here, then copied into Quicksilver with its `android/scripts/wallpaperkit.sh`.
