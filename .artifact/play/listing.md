# Play store listing copy

Paste into Play Console, Store presence, Store listings. Each paragraph is one line, so it pastes without stray line breaks.

`validate.py` in the `play-store-assets` skill checks the counts in the first three headings against the text.

## App name — 18 / 30

```
Artifact Wallpaper
```

## Short description — 79 / 80

```
Pick two colors and get a gradient wallpaper that shifts as you tilt the phone.
```

## Full description — 1534 / 4000

```
You find a good photo for your home screen, set it, and half your app names disappear into it.

Artifact Wallpaper makes the wallpaper from colors you pick. One color gives a gradient that runs from a little lighter to a little darker. Choose a bottom color of your own, and a middle one if you want it, or keep one flat color. Once it is your wallpaper, the home screen behind the editor changes as you drag.

It is a live wallpaper, so it moves a little. When the screen wakes, it slides up and brightens. With Tilt-lighting on, the gradient leans toward the side of the phone you tip down. With Parallax on, it shifts as you swipe between home screen pages, if your launcher reports them. Both are switches under Effects.

WHAT YOU CAN ADD

Texture: Damask, Linen, Herringbone, Reeded, Seeded, Plaster, Hammered or Mosaic. Your colors light it.

Curve: bends the wallpaper inward or outward.

Highlight: a shine that needs a texture or a curve to show on.

Photo: choose one from your photos or files, or take one with the camera app. Your colors go over it in one of seven blends. It starts on Duotone, which prints the photo in your colors with the darker one in the shadows.

Random Colors: picks one of 299 palettes from Sanzo Wada's A Dictionary of Color Combinations.

WHAT IT DOESN'T DO

The app has no internet permission, so it cannot send your photo anywhere. There are no accounts, no ads and no analytics. A photo you choose is kept as a copy inside the app, and removing the app deletes it.

Needs Android 11 or later.
```

## Release notes, 0.2 (en-US) — 460 / 500

```
This is the first build for testers. Artifact Wallpaper is a live wallpaper made from colors you pick: one color, a gradient, or a photo with your colors over it.

Things to try:
- Pick colors, tap the check mark, then confirm in Android's preview.
- Add a texture, a curve and a Highlight.
- Add a photo and go through the blends.
- Tap Random Colors.
- Under Effects, turn Tilt-lighting and Parallax off and on.

Tell us what goes wrong: support@artifact.com
```

## Categorisation

- Type: App. Category: Personalization. Free.
- Contact email: support@artifact.com
- Website: https://wallpaper.fyi
- Privacy policy: https://artifact.com/privacy?Artifact+Wallpaper

## Data safety

Collects no data. Shares no data. The evidence, in this repo:

- `android/app/src/main/AndroidManifest.xml` declares no `uses-permission`. The merged release manifest (`./gradlew :app:processReleaseMainManifest`) has no `android.permission.INTERNET`; its only permission is `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, which androidx.core defines for the app itself.
- The dependencies are `wallpaper-core`, `wallpaperkit` and the androidx Compose and Activity libraries (`android/gradle/libs.versions.toml`). There is no ads, analytics or crash reporting library, and no Google Play services.
- The Kotlin opens no network connection: there is no URL, socket or HTTP client in `android/`.
- A photo comes back from Android's photo picker, its file picker or the camera app (`WallpaperPhotoPicker.kt`), so the app sees only the picture chosen and asks for no storage or camera permission.
- A scaled copy of the photo, at most 3200 pixels on its long side, is kept in the app's files as `wallpaper/picture.png`, with the colors in `wallpaper/color.txt` (`OwnWallpaper.kt`). A camera photo passes through `camera/wallpaper.jpg` in the app's cache.
- With Tilt-lighting on, the gravity sensor is read while the wallpaper shows (`OwnWallpaperService.kt`). The readings move the gradient and are not kept.
- `android:allowBackup` is true, so Android's own backup may copy the app's files into the owner's Google account. That is Android's backup and not collection by the app. The privacy policy doesn't mention it; it says that settings, and anything made in the app, are stored on the device.

Answers for the form: no data collected, no data shared. The questions about encryption in transit and deletion requests don't apply, because nothing is collected.

## Content rating

No violence, no sexual content, no profanity, no gambling. No user interaction: people can't talk to each other or share anything through the app. No purchases. No ads. It doesn't share location.

## Target audience

13 and over. Not directed at children.

## Not verified

- Android 11 (API 30) or later is `minSdk = 30` in `android/app/build.gradle.kts`. The app hasn't been run on an Android 11 device for this listing.
- Curve and Highlight are drawn live on a gradient from Android 13, and once into the picture on a photo (README). How they look on Android 11 and 12 wasn't checked on a device.
- Parallax depends on the launcher telling the wallpaper which page it is on. The listing says "if your launcher reports them"; which launchers do wasn't tested.
- "Confirm in Android's preview": the wording of the button there is Android's and differs between phones.
- The privacy policy is one page that Artifact's apps share, and the address's query fills in this app's name. It says the app collects, stores and shares nothing, has no accounts, analytics, advertising or tracking, and uses the camera or photos only for the feature in use. It was read on 2026-12-28. It says nothing particular to this app: not the photo copy kept in the app's files, and not Android's backup.
