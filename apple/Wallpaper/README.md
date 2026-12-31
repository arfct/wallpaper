# Artifact Wallpaper

A standalone Mac app (bundle id `com.artifact.wallpaper`) that adds a row of wallpapers to System Settings › Wallpaper: Custom, and the presets Ink, Paper, Clay, Ocean, Fern and Berry. Each has Motion and Duration rows in the pane, and Custom has its colors there too. The app's window sets the Custom tile: the colors, a photo and its blend, a texture the photo is seen through, the curve they bend with, the Highlight, and the motion (Still, Drift or Hue) with its duration. Right-click the Custom tile and choose Customize… to open it. The app has no Dock icon. Quicksilver isn't needed.

- `App/` is the window, laid out as the iPad's and the web's are, and its updates ([releasing](../../docs/releasing.md#mac)).
- `Editor/` is the editor's model, its preview and its controls, which the Mac and iPhone apps share.
- `Phone/` is the iPhone app, and `PhoneTests/` its UI tests.
- `Clip/` is what only its App Clip has, and `ClipTests/` the clip's UI tests ([App Clip](#app-clip)).
- `Extension/` is a `com.apple.wallpaper` extension, which WallpaperAgent runs whether or not the app is open.
- `Shared/` is the drawing and the settings, which both use. The settings are in the app group's container; each save posts a Darwin notification and the extension draws again.

In Dark Mode each wallpaper is drawn darker, and changes with the system's appearance. The window's sun button chooses the look to edit, Light or Dark; for Dark, its menu also has Automatic, Same as Light and Custom ([plan](../../docs/plans/2026-12-27-dark-mode.md)).

The colors, surfaces and washes come from `../WallpaperKit`. A moving wallpaper with a Highlight is masks over gradients the window server runs, which is near the still picture and not equal to it. A photo is always still, and so is everything while Reduce Motion is on.

## Run

    xcodegen generate
    xcodebuild -project ArtifactWallpaper.xcodeproj -scheme ArtifactWallpaper -configuration Release -derivedDataPath build build
    open "build/Build/Products/Release/Artifact Wallpaper.app"

Then choose a tile under Artifact Wallpaper in System Settings › Wallpaper. If it isn't listed, quit System Settings and open it again. Logs: `log stream --predicate 'subsystem == "com.artifact.wallpaper"'`.

## iPhone and iPad

The iPhone and iPad app (`com.artifact.wallpaper`, scheme `WallpaperPhone`) shows the wallpaper drawn small in the display's own shape, with the effects under it and a row for the one selected. With an effect selected, a drag or pinch on the preview sizes the texture, bends the sheet, moves the light, or moves and sizes the photo. The preview can also fill the display under the controls, and Close shows it alone. On an iPhone Duo a button previews the other screen. The wallpaper is always drawn for the largest screen on its side, and a smaller one shows the middle of it. iOS tells an app only about the screen it is on, so `Phone/Screens.swift` reads each screen when the app is on it and keeps it; until then it uses listed values for the model. The places of the light and the photo are kept beside the wallpaper's line in `settings.json`, since the web and Android don't draw them. iOS lets no app set the wallpaper, so there are two ways to use it:

- **Set** runs a shortcut named Apply Wallpaper, which the person adds once. When Shortcuts says there is none by that name, the app offers it. It has four actions: the app's Artifact Wallpaper, which makes the picture; Apple's Get Current Wallpaper; Apple's Set Wallpaper Photo, which puts the picture on that wallpaper, for the Lock Screen and the Home Screen; and Nothing, without which Shortcuts asks to output the wallpaper. With no wallpaper chosen, Set Wallpaper Photo reuses one it made earlier, not the current one. Shortcuts then opens `artifactwallpaper://set` or `artifactwallpaper://failed`. Set Wallpaper Photo fails unless the current wallpaper is an ordinary photo.
  Add Shortcut opens `WallpaperShortcut.link`, the shortcut shared from Nicholas's iCloud, which opens Shortcuts at its Add Shortcut screen. To change the shortcut, edit it in Shortcuts, use Share > Copy iCloud Link, and put the new link there. The app runs it by name, so a new name goes in `WallpaperShortcut` too.
- **Save to Photos**, the button under it, adds the picture, and Photos' share sheet has Use as Wallpaper.

When Shortcuts opens `artifactwallpaper://set`, the picture it was given goes to our other apps, with the screens it was set on ([Sharing](../../README.md#sharing)). `GivenPicture` holds it until then, so a wallpaper that wasn't set isn't shared.

The picture is the size of the display the app was last on. There is no Motion, because the picture is still.

The shortcut names its action by the Swift type, `MakeWallpaper`, not by its title, Artifact Wallpaper, so renaming the type breaks the shared shortcut and those already added.

    xcodebuild test -project ArtifactWallpaper.xcodeproj -scheme WallpaperPhone -derivedDataPath build -destination "platform=iOS Simulator,name=iPhone 18 Pro"

The simulator draws every photo wallpaper black, so look at a set wallpaper on a phone.

## App Clip

`WallpaperClip` (`com.artifact.wallpaper.clip`) is the iPhone and iPad app's own code compiled with `APPCLIP`, for making a wallpaper without installing the app. A `https://wallpaper.fyi/edit#…` link opens it with the link's wallpaper (`Phone/WallpaperLink.swift`). Once the app is installed the same link opens the app, which asks before it replaces the wallpaper there.

- **What it leaves out.** App Intents and PhotoKit do nothing in a clip, so it can't run the shortcut or save to Photos. Set Wallpaper offers the full app instead, and Share gives the picture to the share sheet, which has no Save Image. The system's photo picker still works, because it runs outside the clip.
- **The wallpaper goes to the app.** The clip keeps it in the app group `group.com.artifact.wallpaper`. The app takes it the first time it opens without a wallpaper of its own, and clears the clip's.
- **A link opened again doesn't undo edits.** Opened from the App Library, a clip is given its last link again, so it ignores a link it has just opened.
- **Size.** The unthinned Release build is 10.3 MB, 8.5 MB of it the layered icon. A clip opened from a scanned code can be 15 MB.

The `WallpaperClip` scheme runs the clip by itself, opened with the link in `_XCAppClipURL`. Change the link there to try another. Its tests are in `ClipTests/`:

    xcodebuild test -project ArtifactWallpaper.xcodeproj -scheme WallpaperClip -derivedDataPath build -destination "platform=iOS Simulator,name=iPhone 18 Pro"

A real link opens the clip for everyone once these are done:

1. wallpaper.fyi is deployed with `/.well-known/apple-app-site-association` (`web/src/site.ts`), which names the clip.
2. The app is on the App Store with a build that has the clip. TestFlight can try it before that.
3. App Store Connect has the default App Clip experience, and an advanced one for `https://wallpaper.fyi/edit`. Each needs a header image, 1800 × 1200, and a subtitle of 56 characters or fewer.
4. `web/index.html` has the banner, which needs the app on the store: `<meta name="apple-itunes-app" content="app-id=6853150773, app-clip-bundle-id=com.artifact.wallpaper.clip">`. Add `app-clip-display=card` for the card in place of the banner.

A development build on a phone can be opened from a real link sooner: Settings › Developer › App Clips Testing › Local Experiences, with the prefix `https://wallpaper.fyi/edit` and the clip's bundle ID.

## Limits

- The extension point and its classes are private API. A macOS update can break them, and App Review Guideline 2.5.1 allows only public APIs, so this can't go to the Mac App Store.
- The private-API plumbing follows Aerial's wallpaper extension, MIT: `Extension/LICENSE-Aerial`.

## Checked on 2026-12-23, macOS 27.2.1

- System Settings lists the tiles. Ink, chosen there, draws on the desktop.
- WallpaperAgent takes the still image of Ink and finishes its export without an exception. The exported picture itself hasn't been looked at.
- Customize…, chosen through accessibility, opens the app in front. A right-click by hand hasn't been tried.
- Not checked: the Lock Screen and the screen saver; the photo file picker; CPU and GPU use; sleep and wake; more than one display.
