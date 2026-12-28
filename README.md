# Artifact Wallpaper

Wallpapers made of color, gradients, textures they light, and washed photos, for Android, iPhone, iPad, the Mac and the web.

- `android/wallpaper-core`: the colors, washes and motion, in plain Kotlin.
- `android/wallpaperkit`: the live wallpaper, what it keeps, and the sheet that edits it.
- `android/app`: the standalone Android app, `com.artifact.wallpaper`.
- `apple/WallpaperKit`: the Swift port of the colors, textures and washes.
- `apple/Wallpaper`: the Mac app and its wallpaper extension, and the iPhone and iPad app ([README](apple/Wallpaper/README.md)).
- `web`: wallpaper.fyi, with a TypeScript port of the same drawing in `web/src/core`.
- `tools/textures.py`: takes Damask's outlines, Linen's threads and Mosaic's shades from their pictures, and writes them into both kits.
- `docs/plans`: why it is as it is.

The Kotlin, the Swift and the TypeScript draw the same picture. `android/wallpaper-core/src/test/resources/golden.json` holds all three to it; after changing the drawing, write it again with `WALLPAPER_FIXTURE_WRITE=1 ./gradlew :wallpaper-core:test`.

## Build

    cd android && ./gradlew :app:assembleDebug :wallpaper-core:test
    cd apple/WallpaperKit && swift test
    cd web && npm ci && npm test && npm run build

Android needs JDK 21 and the SDK's platform 37.

## Web

`npm run dev` in `web` serves the page. A shader draws the wallpaper on the page (`renderer.ts`); the downloaded picture is drawn by `src/core`, which the fixture checks. A change to the drawing is made in both. Photos stay in the browser: nothing is uploaded.

Styles are Tailwind, in `index.html` and `src/style.css`. `src/squircle.css` is a copy of `box.css` from arfct/squircle; change it there first.

The page's address holds the colors and texture as the line the apps keep, with underscores for spaces.

The "Deploy web" workflow, run by hand from `main`, publishes to the Cloudflare Worker `wallpaper-fyi`.

## Textures

Every texture is drawn from shapes by `WallpaperSurface`, in the Kotlin and the Swift, and by `web/src/core/surface.ts`. A surface gives each pixel a height, whose slope the light falls on, a sheen of its own, and, for glass or metal, an aim: the way its light comes from besides the slope's. To add one, draw it in all three, add it to both `WallpaperTexture.Kind`s and the web's `KINDS`, then write the fixture again. A texture's key is kept with the wallpaper, so it can't be renamed later.

A texture over a photo, which it bends as glass does, is in the web version alone: `behind` in `web/src/core/texture.ts`, and the shader. `web/test/glass.test.ts` checks it.

Curve and Lightbox are in the web version, in `web/src/core/curve.ts` and `texture.ts`, and in the Mac, iPhone and iPad apps, in `WallpaperCurve.swift` and `WallpaperTexture.swift` (#23). `web/test/curve.json` holds the two to the same pictures; `CURVE_FIXTURE_WRITE=1 npm test` in `web/` writes it again. Android doesn't have them, and can't read a line that has either.

## Palettes

Random Colors picks one of Sanzo Wada's palettes. `palettes/sanzo-wada.json` is `data/palettes.min.json` from [arfct/sanzo-wada-colors](https://github.com/arfct/sanzo-wada-colors) at `573f0a7`, unedited, with its `NOTICE` beside it. There is a copy in each kit, and the web reads the Kotlin's. To update it, replace both copies and the commit here.

A gradient holds two or three colors, so `WallpaperPalettes` offers the 299 palettes that have two or three and skips the 282 that have more.

## Embedding

Quicksilver for Android embeds `wallpaper-core` and `wallpaperkit`. An app that does the same:

1. Includes both modules under those names. Their dependencies come from the app's own version catalog, with the names in `android/gradle/libs.versions.toml`.
2. Subclasses `OwnWallpaperService` and declares the subclass in its manifest, as `android/app` does. Android remembers a set wallpaper by that class's name, so it can't be renamed later.
3. Calls `OwnWallpaper.install(Host(...))` in `Application.onCreate`.
4. Keeps a `WallpaperEditor`, gives its activity a `WallpaperPhotoPicker`, and composes `WallpaperSheet(editor)`, in a sheet of its own if it has one.

`OwnWallpaper.load` gives the app the wallpaper's pixels, and `OwnWallpaper.key` a name for syncing it.

Changes to the wallpaper are made here, then copied into Quicksilver with its `android/scripts/wallpaperkit.sh`.

## License

MIT; see [LICENSE](LICENSE). That covers the pictures in `tools/sources`: Artifact made Linen and Mosaic, and Damask was generated.
