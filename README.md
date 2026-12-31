# Artifact Wallpaper

Wallpapers made of color, gradients, textures they light, and washed photos, for Android, iPhone, iPad, the Mac and the web.

- `android/wallpaper-core`: the colors, washes and motion, in plain Kotlin.
- `android/wallpaperkit`: the live wallpaper, what it keeps, and what edits it: a full-screen editor and a sheet.
- `android/aboutkit`, `apple/AboutKit`: the About screen, for any of our apps ([About](#about)).
- `android/app`: the standalone Android app, `com.artifact.wallpaper`.
- `apple/SharedWallpaper`: gives the wallpaper set on an iPhone or iPad to our other apps ([Sharing](#sharing)).
- `apple/WallpaperKit`: the Swift port of the colors, textures and washes.
- `apple/Wallpaper`: the Mac app and its wallpaper extension, and the iPhone and iPad app ([README](apple/Wallpaper/README.md)).
- `web`: wallpaper.fyi, with a TypeScript port of the same drawing in `web/src/core`.
- `tools/textures.py`: takes Damask's outlines, Linen's threads and Mosaic's shades from `tools/sources`, and writes them into both kits.
- `scripts/release.sh`: builds and releases the apps.
- `docs/plans`: why it is as it is.

The Kotlin, the Swift and the TypeScript draw the same picture. `android/wallpaper-core/src/test/resources/golden.json` holds all three to it; after changing the drawing, write it again with `WALLPAPER_FIXTURE_WRITE=1 ./gradlew :wallpaper-core:test`.

## Build

    cd android && ./gradlew :app:assembleDebug :wallpaper-core:test
    cd apple/WallpaperKit && swift test
    cd apple/SharedWallpaper && swift test
    cd web && npm ci && npm test && npm run build

Android needs JDK 21 and the SDK's platform 37.

The checks build the Mac and iOS apps too. [docs/releasing.md](docs/releasing.md) has TestFlight, Play and the Mac app's updates.

## Web

`npm run dev` in `web` serves the page. A shader draws the wallpaper on the page (`renderer.ts`), in a worker (`painter.ts`) so that drawing never holds up a drag; the downloaded picture is drawn by `src/core`, which the fixture checks. A change to the drawing is made in both. Photos stay in the browser, unless someone sends feedback with a picture of the page that shows one.

Send Feedback opens [Revision](https://github.com/arfct/revision)'s sheet, which `index.html` loads from `feedback.artifact.com`. The button stays hidden if the script doesn't load. Reports go to the repo that the relay's `wrangler.jsonc` names for `wallpaper`: `arfct/internal`, because this one is public.

Styles are Tailwind, in `index.html` and `src/style.css`. `src/squircle.css` is a copy of `box.css` from arfct/squircle; change it there first.

`/` shows a wallpaper over the whole window, with links to the apps and buttons to download or shuffle it, and goes through palettes and textures at random (`sequence.ts`). Edit takes the one that is showing to `/edit`, which is the editor: the same page, answered at both by `site.ts`. A wallpaper in the address of `/` stays as it is, and so does one made in the editor when Back returns there.

The page's address holds the colors and texture as the line the apps keep, with underscores for spaces. If the light was moved, `&light=x,y` follows it, and it isn't on the line because an older app refuses a line with a word it doesn't know. A photo and its place aren't in the address.

The "Deploy web" workflow, run by hand from `main`, publishes to the Cloudflare Worker `wallpaper-fyi`.

## Textures

Every texture is drawn from shapes by `WallpaperSurface`, in the Kotlin and the Swift, and by `web/src/core/surface.ts`. A surface gives each pixel a height, whose slope the light falls on, a sheen of its own, and, for glass or metal, an aim: the way its light comes from besides the slope's. To add one, draw it in all three, add it to both `WallpaperTexture.Kind`s and the web's `KINDS`, then write the fixture again. A texture's key is kept with the wallpaper, so it can't be renamed later.

A photo can be seen through a texture, which bends it as glass does and blurs it by an amount of the texture's own, times the image's Blur: `behind` in `web/src/core/texture.ts` and `blur.ts`, and in both `WallpaperTexture`s and `WallpaperBlur`s. `web/test/glass.json` holds the three to the same pictures; `GLASS_FIXTURE_WRITE=1 npm test` in `web/` writes it again.

Curve and Highlight (`reflect` on the line) are in `web/src/core/curve.ts` and `texture.ts`, and in both kits' `WallpaperCurve` and `WallpaperTexture`. `web/test/curve.json` holds the three to the same pictures; `CURVE_FIXTURE_WRITE=1 npm test` in `web/` writes it again. An Android version from before them can't read a line that has either. Android draws them live from Android 13 for colors, in `SurfaceShader.kt`, and once into the bitmap for a photo.

## Palettes

Random Colors picks one of Sanzo Wada's palettes. `palettes/sanzo-wada.json` is `data/palettes.min.json` from [arfct/sanzo-wada-colors](https://github.com/arfct/sanzo-wada-colors) at `573f0a7`, unedited, with its `NOTICE` beside it. There is a copy in each kit, and the web reads the Kotlin's. To update it, replace both copies and the commit here.

A gradient holds two or three colors, so `WallpaperPalettes` offers the 299 palettes that have two or three and skips the 282 that have more.

## About

`android/aboutkit` and `apple/AboutKit` are the start of an About screen all our apps can have: the icon, the version and build, the website, the support address and the privacy policy, which both stores require a link to inside the app. The website's row opens the share sheet, which has the browser as a choice, and the button at the top right shares the app's store page. Neither knows anything about Wallpaper, and an app copies the folder it needs as it is.

- **Android:** include `:aboutkit`, with `play-app-update` in the version catalog, and compose `AboutSheet(AboutLinks(site, support, privacy), onDismiss)`. Each time it opens, it asks Google Play for a newer build, and its Google Play row opens the app's page there. An app that isn't on Play passes `play = null`, and has no share button.
- **iPhone and iPad:** add the package and show `AboutView(name:site:support:privacy:appStoreID:)` in a sheet. Without an `appStoreID` there is no share button. It doesn't check the App Store.

## Sharing

An app can't see the wallpaper behind it on iOS. When Shortcuts says it set ours, the iPhone and iPad app puts it in the app group `group.com.artifact.shared`, where any app of our team can read it:

- `wallpaper/<id>.png` is the picture, the same bytes iOS was given.
- `wallpaper/set.json` names it, and has its size and scale, when it was set, each of the device's screens (points, pixels and corner radii), which one the app was on, and whether that was on its side.

To read it, an app:

1. Adds `group.com.artifact.shared` to its app groups.
2. Copies `apple/SharedWallpaper` as it is, and adds the package.
3. Calls `SharedWallpaper.load()`, and draws `image` at `wallpaper.frame(covering:)` of the screen's size. On the screen it was made for, a pixel of the picture is a pixel of the screen.
4. Loads again when it comes to the front, or on the Darwin notification `SharedWallpaper.changed`.

It is the last wallpaper this app set, which may not be the one there now: iOS doesn't say when another takes its place. One saved to Photos and set from there isn't shared, because iOS doesn't say that either. Nor are the dimming in Dark Mode and the blur a person can choose for the Home Screen.

## Embedding

Quicksilver for Android embeds `wallpaper-core` and `wallpaperkit`. An app that does the same:

1. Includes both modules under those names. Their dependencies come from the app's own version catalog, with the names in `android/gradle/libs.versions.toml`.
2. Subclasses `OwnWallpaperService` and declares the subclass in its manifest, as `android/app` does. Android remembers a set wallpaper by that class's name, so it can't be renamed later.
3. Calls `OwnWallpaper.install(Host(...))` in `Application.onCreate`.
4. Keeps a `WallpaperEditor`, gives its activity a `WallpaperPhotoPicker`, and composes `WallpaperSheet(editor)`, in a sheet of its own if it has one, or `WallpaperEditorScreen(editor)` over the whole window.
5. To show the editor's preview behind the app's own screen, as a launcher does, sets `editor.overlay` to a picture of that screen, clear where the wallpaper shows, after `editor.open()` and whenever the display's shape changes.

`OwnWallpaper.load` gives the app the wallpaper's pixels, and `OwnWallpaper.key` a name for syncing it.

Changes to the wallpaper are made here, then copied into Quicksilver with its `android/scripts/wallpaperkit.sh`.

## License

The code, `linen.png` and `mosaic.png` are MIT; see [LICENSE](LICENSE). Damask's artwork is not: `tools/sources/damask.svg`, and the `damask` file in each kit.
