# Play store listing copy

Paste into Play Console, Store presence, Store listings. Each paragraph is one line, so it pastes without stray line breaks.

The text describes the editor in `android/wallpaperkit` and `android/app` at commit `fe99d7a`, with the labels it shows. What a reader can check: `validate.py` in the `play-store-assets` skill checks the counts in the first three headings against the text, the effects' names are `EditorModel.Effect` in `EditorModel.kt`, and the two switches are `MotionItems` in `WallpaperSheet.kt`, which the More button in `WallpaperEditorScreen.kt` opens.

## App name — 18 / 30

```
Artifact Wallpaper
```

## Short description — 79 / 80

```
Pick two colors and get a gradient wallpaper that shifts as you tilt the phone.
```

## Full description — 2237 / 4000

```
You find a good photo for your home screen, set it, and half your app names disappear into it.

Artifact Wallpaper makes the wallpaper from colors you pick. One color gives a gradient that runs from a little lighter to a little darker. Choose a bottom color of your own, and a middle one if you want it, or keep one flat color. The editor draws it small, in the shape of your screen, and redraws as you drag. Tap the check mark to keep it. The first time, Android shows its own preview, where you set it as your wallpaper.

It is a live wallpaper, so it moves a little. When the screen wakes, it slides up and brightens. With Tilt-lighting on, the gradient leans toward the side of the phone you tip down. With Parallax on, it shifts as you swipe between home screen pages, if your launcher reports them. Both are switches under the three-dot More button, and both start on. Nothing moves while Android's animations are turned off.

WHAT YOU CAN ADD

Under the preview are five buttons: Color, Image, Texture, Bend and Lighting. Tap one that is off to add it. The minus on its row takes it off.

Image: choose a file or a photo, or take one with the camera app. Your colors go over it in one of seven blends. It starts on Recolor, which prints the photo in your colors, the top one in the highlights and the bottom one in the shadows. Drag on the preview to move the photo, and pinch to make it larger.

Texture: Damask, Linen, Herringbone, Reeded, Seeded, Plaster, Hammered or Mosaic. Your colors light it. Two sliders set its depth and Size, and a pinch on the preview sizes it too.

Bend: curves the wallpaper inward or outward. The kinds are Vertical, Horizontal, Spherical and Pillow. Drag up, down or sideways on the preview to bend it.

Lighting: a highlight, which needs a Texture or a Bend to show on. Touch the preview where the light should be.

Random Colors: the dice on the Color row puts in one of 299 palettes from Sanzo Wada's A Dictionary of Color Combinations.

WHAT IT DOESN'T DO

The app never sends your photo anywhere. It goes online for one thing: when you open a wallpaper link that has an image from the web, it loads that image from its address. There are no accounts, no ads and no analytics. A photo you choose is kept as a copy inside the app, and removing the app deletes it.

Needs Android 11 or later.
```

## Open testing

Release notes for the open testing track, 1.0 (en-US) — 494 / 500. They describe the app to someone who has never seen it and use the editor's current labels. They take the place of the notes written for the first testers, which named the old editor's Curve, Highlight and Effects.

```
Artifact Wallpaper is a live wallpaper made from colors you pick: one color, a gradient, or a photo with your colors over it.

Things to try:
- Pick colors, tap the check mark, then confirm in Android's preview.
- Tap Texture, Bend and Lighting, and drag or pinch on the preview.
- Tap Image, choose a photo and go through the blends.
- Tap the dice for Random Colors.
- Under the three-dot More button, turn Tilt-lighting and Parallax off and on.

Tell us what goes wrong: support@artifact.com
```

## Categorisation

- Type: App. Category: Personalization. Free.
- Contact email: support@artifact.com
- Website: https://wallpaper.fyi
- Privacy policy: https://artifact.com/privacy?Artifact+Wallpaper

## Data safety

Collects no data. Shares no data. The evidence, in this repo:

- `android/app/src/main/AndroidManifest.xml` declares one `uses-permission`, `android.permission.INTERNET`, for the image a link names. The merged release manifest (`./gradlew :app:processReleaseMainManifest`) also has `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, which androidx.core defines for the app itself.
- The dependencies are `wallpaper-core`, `wallpaperkit`, `aboutkit`, the androidx Compose and Activity libraries, and Google's Play In-App Updates library (`android/gradle/libs.versions.toml`). There is no ads, analytics or crash reporting library.
- Opening About has the Play Store app check for a newer build. Google [says](https://developer.android.com/guide/playcore/in-app-updates#data-safety) that Play then collects device metadata, the app's version and its installed modules, encrypted and not shared, and leaves it to the developer how to answer the form. We receive none of it.
- The Kotlin opens one kind of network connection: `WebImage.kt` downloads the image a link names, from that image's own site. Nothing goes to us.
- A photo comes back from Android's photo picker, its file picker or the camera app (`WallpaperPhotoPicker.kt`), so the app sees only the picture chosen and asks for no storage or camera permission.
- A scaled copy of the photo, at most 3200 pixels on its long side, is kept in the app's files as `wallpaper/picture.png`, with the colors in `wallpaper/color.txt` and the places of the light and the photo in `wallpaper/placed.txt` (`OwnWallpaper.kt`). A camera photo passes through `camera/wallpaper.jpg` in the app's cache.
- With Tilt-lighting on, the gravity sensor is read while the wallpaper shows (`OwnWallpaperService.kt`). The readings move the gradient and are not kept.
- `android:allowBackup` is true, so Android's own backup may copy the app's files into the owner's Google account. That is Android's backup and not collection by the app. The privacy policy doesn't mention it; it says that settings, and anything made in the app, are stored on the device.

Answers for the form: no data collected, no data shared. The questions about encryption in transit and deletion requests don't apply, because nothing is collected.

## Content rating

No violence, no sexual content, no profanity, no gambling. No user interaction: people can't talk to each other or share anything through the app. No purchases. No ads. It doesn't share location.

## Target audience

13 and over. Not directed at children.

## Not verified

- Android 11 (API 30) or later is `minSdk = 30` in `android/app/build.gradle.kts`. The app hasn't been run on an Android 11 device for this listing.
- The full description and the release notes were corrected on 2026-12-28 from the code of the current editor (`WallpaperEditorScreen.kt`, `EditorModel.kt`). The labels were then read from build 27 running on an emulator. The drags and pinches on the preview were read in the code and not tried.
- The earlier text said the home screen behind the editor changes as you drag. The current editor covers the whole window and leaves the kept wallpaper as it is until the check mark, so that sentence was taken out.
- The dice has no visible name. Random Colors is what a screen reader says for it. Lighting's row is named Highlight inside the app, under a button named Lighting.
- "Nothing moves while Android's animations are turned off" is `moving()` in `OwnWallpaperService.kt`. Not tried on a device.
- Bend and Lighting are drawn live on a gradient from Android 13, and once into the picture on a photo (README). How they look on Android 11 and 12 wasn't checked on a device.
- The screenshots were retaken from build 27 on 2026-12-28 with `../src/play-shots.py`. The tablet ones are the phone emulator at a tablet's size, not a tablet.
- Parallax depends on the launcher telling the wallpaper which page it is on. The listing says "if your launcher reports them"; which launchers do wasn't tested.
- "Confirm in Android's preview": the wording of the button there is Android's and differs between phones.
- The privacy policy is one page that Artifact's apps share, and the address's query fills in this app's name. It says the app collects, stores and shares nothing, has no accounts, analytics, advertising or tracking, and uses the camera or photos only for the feature in use. It was read on 2026-12-28. It says nothing particular to this app: not the photo copy kept in the app's files, and not Android's backup.
