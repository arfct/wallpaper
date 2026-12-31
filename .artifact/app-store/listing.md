# Artifact Wallpaper: App Store listing

Every App Store Connect field and answer for the iPhone and iPad app, in the order the form asks. The number after a field is what the copy uses against Apple's limit, counted in code. Each fenced block pastes as it is: one line per paragraph, plain text.

Status: **The copy, the answers and the screenshots were entered on 2026-12-28 and read back. App Privacy was published the same day. Not submitted for review.**

App: **Artifact Wallpaper** · `com.artifact.wallpaper` · version 1.0 · iOS and iPadOS 26.0 and later · iPhone and iPad

The copy follows the `store-voice` skill and describes `apple/Wallpaper/Phone` at commit `fe99d7a`, with the labels the app shows. What a reader can check: every label and number in the copy is in `apple/Wallpaper/Phone/EffectControls.swift`, `PhoneEditor.swift` and `PhonePicture.swift`, or in `apple/WallpaperKit/Sources`, and each count is the length of its block in characters.

## Name (30): 19

```
Artifact: Wallpaper
```

Set in App Store Connect. Don't change it. The copy everywhere else says Artifact Wallpaper, and the name under the icon is Wallpaper.

## Subtitle (30): 25

```
Made from colors you pick
```

## Promotional text (170): 166

```
Pick two colors for a gradient. Add a texture they light, bend it, or print a photo in them. The check mark sets it as your wallpaper through a shortcut you add once.
```

## Description (4000): 3652

```
You find a good photo for your Home Screen, set it, and half your app names disappear into it.

Artifact Wallpaper makes the wallpaper from colors you pick. One color gives a gradient that runs from a little lighter to a little darker. Choose a bottom color of your own, and a middle one if you want it, or keep one flat color. The editor draws it small, in the shape of your screen, and redraws as you drag.

Then it has to get onto the screen, and iOS doesn't let an app set the wallpaper. So the app makes a picture, and a shortcut you add once sets it. Or save the picture to Photos and set it from there.

WHAT YOU CAN ADD

Under the preview are five buttons: Color, Image, Texture, Bend and Lighting. Tap one that is off to add it. The minus on its row takes it off.

Color: Solid, Auto or Custom. Auto makes the gradient from one color. Custom has a top and a bottom color, and a middle one you can slide up or down. The arrows turn the gradient over. The dice puts in one of 299 palettes of two or three colors from Sanzo Wada's A Dictionary of Color Combinations.

Image: choose a photo from your library or a picture from Files. Your colors go over it in one of seven blends: Recolor, Darken, Lighten, Soft, Bold, Tint or Fade. It starts on Recolor, which prints the photo in your colors, the top one in the highlights and the bottom one in the shadows. Drag on the preview to move the photo, and pinch to make it larger.

Texture: Damask, Linen, Herringbone, Reeded, Seeded, Plaster, Hammered or Mosaic. Your colors light it, and a photo is seen through it. Two sliders set its depth and Size, and a pinch on the preview sizes it too.

Bend: curves the wallpaper inward or outward. The kinds are Vertical, Horizontal, Spherical and Pillow. Drag up, down or sideways on the preview to bend it.

Lighting: a highlight, which needs a Texture or a Bend to show on. Drag on the preview to move the light.

Two more buttons sit beside the preview. One fills the screen with the preview. The X hides the controls so you see the wallpaper alone, and a tap brings them back.

GETTING IT ONTO YOUR SCREEN

• Set Wallpaper is the blue check mark. It runs a shortcut named Apply Wallpaper. If you don't have the shortcut yet, the app offers it: tap Add Shortcut, then Add Shortcut again in Shortcuts, then come back and tap Set Wallpaper. The shortcut replaces the wallpaper on your Lock Screen and Home Screen, and iOS asks for permission the first time.

• The shortcut works only if your current wallpaper is an ordinary photo. Shortcuts can't replace Photo Shuffle, Weather, Astronomy, Color or Emoji wallpapers. If yours is one of those, use Save to Photos.

• Save to Photos is the button under the check mark. It adds the picture to your library. Open it in Photos, tap Share, then tap Use as Wallpaper.

The picture is made at the pixel size of your screen. On an iPhone Duo it is made for the inner screen, the outer screen shows the middle of it, and a button previews the screen the app isn't on.

WHAT IT DOESN'T DO

The wallpaper doesn't move. It is a still picture.

There are no accounts, no ads and no analytics, and nothing you make is sent anywhere. The app goes online for one thing: when you open a wallpaper link that has an image from the web, it loads that image from its address. Its links open in other apps: Add Shortcut in Shortcuts, and the website, support address and privacy policy, under About, in your browser and mail app.

It asks for one permission, to add to your photo library, and only when you tap Save to Photos. It can't read your library. You hand it the one photo you choose.

A photo you choose is kept as a copy inside the app. Removing the photo from the wallpaper, or removing the app, deletes it.
```

## Keywords (100): 99

```
gradient,duotone,texture,background,lock,home,screen,photo,palette,linen,damask,mosaic,plaster,tint
```

No spaces after commas. No word repeats the name or the subtitle, and none is another company's trademark.

## App Review notes (4000): 3976

```
No account or sign-in. The app opens straight into its editor, and every feature is on that one screen. It runs on iPhone and iPad. The wallpaper it makes is a still picture.

HOW TO REACH EACH FEATURE
1. Color (selected at launch): tap a dot on the preview to choose that color, then drag in the color field and the hue strip beside it. The row under the preview has a Solid / Auto / Custom menu, Swap Colors (arrows) and Random Colors (dice). With Custom, drag the middle color's dot to move it. With an image there is a second row: a blend menu, starting on Recolor, and a strength slider.
2. Image: tap Image, then Choose Photo… (the system photo picker) or Choose File… (the Files picker). The row then has Photos and Files buttons, to choose another. Drag on the preview to move the photo and pinch to zoom.
3. Texture: tap Texture. The row has a menu of eight textures, a depth slider and a Size slider. Pinch on the preview to size it.
4. Bend: tap Bend. The row has a menu (Vertical, Horizontal, Spherical, Pillow) and an amount slider. Drag on the preview to bend.
5. Lighting: available once there is a Texture or a Bend. Drag on the preview to move the light. The row has a strength slider.
6. The minus at the end of a row removes that effect.
7. Buttons beside the preview, top to bottom: Close (X) shows the wallpaper alone, and a tap brings the editor back; Set Wallpaper (blue check mark); Save to Photos; on a device with two screens only, a button that previews the other screen; Full screen preview; More (three dots), which has About. About has the version and the privacy policy link.

SET WALLPAPER
iOS has no API for an app to set the wallpaper, and the app doesn't try to. It uses only public API:
- The app has one App Intent, Artifact Wallpaper, which returns the current wallpaper as a PNG file.
- The person adds a shortcut named Apply Wallpaper, once. The app's Add Shortcut button opens an iCloud link, which opens Shortcuts at its Add Shortcut screen. The shortcut has four actions: the app's Artifact Wallpaper, then Apple's Get Current Wallpaper, Set Wallpaper Photo, for the Lock Screen and the Home Screen, and Nothing.
- The check mark opens the public shortcuts://x-callback-url/run-shortcut URL with that shortcut's name. Shortcuts runs it, asks the person for permission the first time, and returns to the app through the app's own URL scheme (artifactwallpaper://set or artifactwallpaper://failed). The app then shows "Wallpaper set", or says it wasn't set and what to check.

To test it: tap the check mark. When Shortcuts reports that the shortcut isn't there, the app shows an alert. Tap Add Shortcut, tap Add Shortcut again in Shortcuts, return to the app and tap Set Wallpaper.

One limit, which is Apple's: the Set Wallpaper Photo action fails unless the device's current wallpaper is an ordinary photo. It can't replace Photo Shuffle, Weather, Astronomy, Color or Emoji wallpapers. Please set a photo as the wallpaper in Settings before testing.

SAVE TO PHOTOS
The Save to Photos button asks for add-only access to the photo library (NSPhotoLibraryAddUsageDescription), and only at that moment. The app never asks to read the library. It adds one PNG, which Photos can set with Share > Use as Wallpaper. This path needs no shortcut.

PHOTOS AND FILES
A photo comes from the system photo picker or the Files picker, so the app receives only the item chosen and asks for no permission. A copy is kept in the app's container until the photo is removed.

NETWORK AND DATA
The app makes one kind of network request: when a person opens a wallpaper.fyi link that names an image by its https address and taps Replace, it downloads that image with URLSession. The request carries nothing about the person or their wallpaper. There are no web views, analytics, ads or third-party SDKs. Its only dependency is our own drawing library. Its links, the shortcut's iCloud link and the three under About, are opened by the system. Nothing is collected. The privacy manifest declares no collected data, no tracking, and UserDefaults with reason CA92.1.

THIRD-PARTY CONTENT
Random Colors uses palettes from Sanzo Wada's A Dictionary of Color Combinations, taken from MIT-licensed data sets.

Contact: support@artifact.com
```

Sign-in required: No. Contact: support@artifact.com.

## Entered in App Store Connect

Entered on 2026-12-28.

### URLs

| Field | Value |
|---|---|
| Support URL | `https://artifact.com/support?Artifact+Wallpaper` |
| Marketing URL | `https://wallpaper.fyi` |
| Privacy Policy URL | `https://artifact.com/privacy?Artifact+Wallpaper` |

### App Information

| Field | Value |
|---|---|
| Copyright | `2026 Artifact Creative Foundation` |
| Primary category | Utilities |
| Secondary category | Photo & Video |
| Price | Free |
| Availability | 175 countries or regions, and new ones as Apple adds them |
| Sign-in required | No |
| Version release | Manually release this version |

Utilities matches the app's own category (`LSApplicationCategoryType: public.app-category.utilities` in `apple/Wallpaper/project.yml`).

### Content Rights

**Does your app contain, show, or access third-party content?** Yes.

Random Colors uses Sanzo Wada's palettes, from `arfct/sanzo-wada-colors`. The notice that ships beside them is `apple/WallpaperKit/Sources/WallpaperKit/Palettes/NOTICE`, which names three MIT-licensed data sets.

### Age rating

Every question answered No or None. The app has no web view, no chat, no ads and no purchases, and nothing a person makes in it is shown to anyone else.

### App Privacy

Published 2026-12-28: **Data Not Collected.** No tracking. The evidence, in this repo:

- `apple/Wallpaper/Phone/PrivacyInfo.xcprivacy` has `NSPrivacyTracking` false, no tracking domains, an empty `NSPrivacyCollectedDataTypes`, and one required-reason API: `UserDefaults`, reason `CA92.1`.
- The app opens one kind of network connection: `OpenedLink.image` in `apple/Wallpaper/Phone/OpenedLink.swift` downloads the image a link names, from that image's own site, with an ephemeral `URLSession`. Nothing goes to us. `Phone`, `Editor`, `Shared`, `apple/AboutKit` and `apple/WallpaperKit/Sources` have no other `URLSession`, no `Network` or `WebKit` import and no web view. The links, the shortcut's iCloud link in `PhonePicture.swift` and those in `apple/AboutKit`, are opened by the system when a person taps them.
- The `WallpaperPhone` target depends on `WallpaperKit` alone (`project.yml`). There is no ads, analytics or crash reporting library. Sparkle belongs to the Mac target.
- A photo comes from `PhotosPicker` or the Files picker (`PhoneEditor.swift`, `EditorParts.swift`), so the app receives only the item chosen and asks for no read permission.
- Save to Photos asks for add-only access (`PHPhotoLibrary.requestAuthorization(for: .addOnly)` in `PhonePicture.swift`), with `NSPhotoLibraryAddUsageDescription` in `project.yml`.
- The wallpaper's settings and a copy of the chosen photo are in the app's Application Support folder, as `wallpaper/settings.json` and `wallpaper/photo` (`Shared/WallpaperStore.swift`). Removing the photo from the wallpaper deletes the copy.
- `UserDefaults` holds the display's size and the screens of a device with two (`PhonePicture.swift`, `Screens.swift`).
- Errors are written to the device's own log with `OSLog`.
- iOS's own backup may copy the app's files into the owner's iCloud account. That is iOS's backup and not collection by the app.

`ITSAppUsesNonExemptEncryption` is false in `project.yml`.

## Screenshots

Five per display size, in one folder each, numbered in display order: `iphone-6.3/`, `ipad-13/` and `iphone-duo-outer/`. Taken on iOS 27.2 simulators from a Release build of `fe99d7a`.

1. Hammered in orange, pink and violet, filling the screen, with Texture selected.
2. A photo in Duotone, with Image selected.
3. The same photo through Reeded.
4. The color picker over a gradient of three colors.
5. Damask alone, with the controls closed.

The photo is Ansel Adams's The Tetons and the Snake River (1942, public domain, National Archives). There are no screenshots of the iPhone Duo's inner screen, and no header or search results image. All of these are optional.

## Counts

| Field | Used | Limit |
|---|---|---|
| Name | 19 | 30 |
| Subtitle | 25 | 30 |
| Promotional text | 166 | 170 |
| Description | 3652 | 4000 |
| Keywords | 99 | 100 |
| App Review notes | 3976 | 4000 |

## Not verified

Everything in the copy was read in the code at `fe99d7a`. None of it was seen running for this listing: the app wasn't built, and no test was run.

- **Set Wallpaper, end to end.** The shortcut's four actions, the permission iOS asks for, and that it replaces both the Lock Screen and the Home Screen are from `apple/Wallpaper/README.md` and the app's own instructions. The shortcut itself is not in this repo, and it wasn't opened or run.
- **"Works only if your current wallpaper is an ordinary photo."** From the README and the app's instructions, which list Photo Shuffle, Weather, Astronomy, Color and Emoji as wallpapers Shortcuts can't replace. Whether that list is complete wasn't tested.
- **"If yours is one of those, use Save to Photos."** Save to Photos doesn't use the shortcut, so it should work whatever the current wallpaper is. Not tried.
- **"Use as Wallpaper" in Photos' share sheet.** From the app's own message after a save. The wording is Apple's.
- **"The picture is made at the pixel size of your screen."** `PhonePicture.display` is the app's window size times the display's scale, kept from when the app was last open. On an iPad where the app is in a window smaller than the screen, the picture would be the window's size. Not checked on an iPad.
- **iPhone Duo.** That the picture is made for the inner screen, that the outer screen shows the middle of it, and the button that previews the other screen are from `Screens.swift` and a UI test. Not seen on a device.
- **"Redraws as you drag."** The preview draws live (`LayerPreview`). How quickly wasn't measured.
- **"Removing the photo from the wallpaper deletes it."** `WallpaperStore.save` removes the file when the wallpaper has no photo. Not checked on a device. Removing the app deleting its files is iOS's behavior.
- **The dice and the arrows** have no visible name. Their accessibility labels are Random Colors and Swap Colors.
- **Lighting's row** is named Highlight inside the app, under a button named Lighting. The copy uses Lighting.
- **299 palettes** is the count of entries with two or three colors in `sanzo-wada.json`, counted in code for this listing.
- **The privacy policy** at the Privacy Policy URL wasn't read for this file. The Play listing records that it was read on 2026-12-28 and says the app collects, stores and shares nothing.
- **Add for Review** hasn't been tried, so App Store Connect may still name something missing.
