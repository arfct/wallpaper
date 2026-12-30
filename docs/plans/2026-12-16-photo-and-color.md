# Photo, color and motion

Moved on 2026-12-26 from plan 49 in [arfct/alchemy](https://github.com/arfct/alchemy/blob/main/plans/49-quicksilver-wallpaper.md), which keeps how Quicksilver's Home reads the wallpaper for its words. `core` below is `android/wallpaper-core`.

## Photo and color (2026-12-16)

One Wallpaper sheet holds both: Color or Photo at its top, then the same swatches, preview and picker. Photo adds Photos and Files beside the switch, a row of blends under the picker (None, Tint, Multiply, Screen, Overlay, Soft light, Color, Duotone) and a Strength slider from the photo (0) to the blend whole (1). The preview is the photo washed, and so is the wallpaper behind the sheet while it is open; Cancel puts the kept one back. Home's hold menu item opens the sheet on what is kept, a photo or a color, in place of the old list of sources.

- The wash is `PhotoWash` in `core`: it works on the P3 pixels of the photo cut to the screen's shape, so the gradient's rake lies on it as on a color wallpaper. Tint, Multiply, Screen, Overlay and Soft light are CSS Compositing's separable blends on the stored channels. Color keeps the photo's OKLab lightness and takes the gradient's hue and vividness at that lightness. Duotone stretches the photo's lightness between its own 1st and 99th percentiles and maps it onto a ramp: a Custom bottom color gives two tones, the bottom color to the shadows and the top one to the highlights, whichever is darker, so Swap turns the photo over (Nicholas, 2026-12-29); Solid or Auto gives a monotone from a shade of the color at L 0.14 through the color to a tint at L 0.97. Each channel gets the gradient's noise before rounding.
- A wash is kept as the color line with `wash <blend> <amount>` after it, in `wallpaper/color.txt` beside `picture.png`; a line without `wash` is still a color in place of the photo. Sync's key is `<picture key>|color:<line>`, so another phone takes the picture, then the wash.
- A photo picked on the sheet is held there until Apply; nothing is kept on Cancel. While a photo is tried the wallpaper washes it at half the screen's size on its worker, the latest request only.
- Each blend keeps its own strength while the sheet is open, so trying another blend and coming back keeps the value.

### Light from the photo, and saturation (2026-12-16)

- Soft light now lays the photo on the gradient: the gradient's colors, lit and shaded by the photo (`photo-soft-light`). The old Soft light, the gradient on the photo, is Soft overlay, under its old key `soft-light`.
- Hard light is the photo on the gradient. Its arithmetic is Overlay's with the gradient on the photo, so it is that blend renamed, under its old key `overlay`; a kept Overlay wash reads as Hard light.
- Both keep Strength. Saturation, from 0 (gray) through 1 (the photo as it is) to 2, applies after any blend, None included. It moves each pixel from its luminance on the stored channels and snaps to 1 near the middle. It is kept as a fourth number after `wash`, left out at 1.

### Auto by default, and a middle color (2026-12-16)

- A first wallpaper is a gradient with the bottom on Auto, not a solid.
- A Custom bottom shows a third dot between the two. Tapping it gives the gradient a middle color, the one the gradient already has there, which the picker and swatches then change; Remove takes it off. Dragging it up or down sets its bias, from 0.25 to 0.75 of the way down.
- The gradient is a quadratic Bézier in OKLab through the middle color half way along its parameter. The bias eases that parameter down the screen: two cubic Béziers in Hermite form through (bias, 0.5), each end at its half's mean slope and the join at their harmonic mean (Fritsch–Carlson), so it never turns back and is nowhere steeper than 3 times a straight line. At 0.5 it is a straight line. A first try with one quadratic easing curve went infinitely steep at the ends at 0.25 and 0.75, a visible band.
- Photo Duotone takes the middle color as a tritone's middle stop, where its dot is on the gradient (Nicholas): moving the dot toward a color leaves that color less of the photo.
- It is kept as `mid L C H bias` after the colors; Auto and Solid drop it.

### The field as Okhsv (2026-12-21)

- Nicholas chose an HSV-style field over the lightness-by-vividness square, whose top row was all white and bottom row all black, which put the hue's purest color part way down its right edge. The field is now Björn Ottosson's Okhsv over Display P3: saturation across, from white or gray to the hue's purest P3 color, and value down to black. Its top right is that color, the hue's cusp, found by bisection on P3's channels in place of Ottosson's sRGB polynomials.
- `Pick` and what is kept are unchanged: a touch on the field gives an OKLCH color, and the thumb is placed by Okhsv's inverse. Along the bottom every saturation is black, so the thumb keeps the saturation last touched there.
- The swatches above the preview and Euclid's shade strip under the field are gone (Nicholas): the field and the hue strip are the picker. Moving the hue keeps the thumb where it is on the field, the same saturation and value in the new hue. A first wallpaper still starts on the first of `ColorWallpaper.SWATCHES`.
- The Color and Photo switch is gone too (Nicholas). The sheet's header is "Wallpaper" with two buttons. The photo button opens a menu: Choose File, Choose Photo, Camera, and Remove while the sheet is on a photo; it is tinted while it is. Remove puts the sheet back on a color, and Apply keeps that color in the photo's place. Camera is the phone's camera app through `ACTION_IMAGE_CAPTURE`, saving into the cache through the app's FileProvider; it asks for Camera first, because the app declares Camera for sites and Android refuses the camera app to an app that declares it without holding it. The Effects button opens a menu of switches, Tilt-lighting the first, for the others to come.
- The header then lost its title (Nicholas): the photo menu, the blend menu and Effects sit at its left, and Cancel and Apply as round icon buttons, a close mark and a filled check, at its right. The blend menu, there while the sheet is on a photo, replaces the row of blend chips under the picker: None and the blends, the one in use checked, and the button tinted while one is. Strength and Saturation stay under the picker.
- Then the sheet lost more (Nicholas). The Saturation slider is gone: the colors chosen are how vivid the result is, and a saturation kept from before stays as it was. The blend menu drops None and Soft overlay and reads Blend (Tint renamed), Duotone, Multiply, Screen, Soft light, Hard light, Color; Strength at 0 is the photo bare, and a photo kept bare opens as Blend at 0. Wallpapers kept with None or Soft overlay still read. The photo and blend buttons are filled only while their menu is open. The middle color's hint row and its Remove button are gone: a swipe sideways on its dot removes it, and TalkBack has it as an action.
- The alternatives rendered for the choice: the square drawn as a disc, the gamut's true slice at one chroma scale, and hue wheels.

### Parallax (2026-12-26)

- A swipe between Home's pages moves the wallpaper the way the pages go, and less far. A color's gradient moves by its center, 0.4 of the screen's width on the first page from Home and less on each one after. A picture moves 3% of the width on the first page, or up to 6% where it is wider than the screen.
- On Home it stands in the middle, where the words' shadows read it. A picture in the screen's shape is scaled up 12% to have room to move; a wider one is not, washed or not.
- Home tells it by Android's wallpaper offsets, only while the wallpaper is Quicksilver's. It follows another launcher's offsets too.
- The Effects menu has a Parallax switch, on by default, this phone's own. Nothing moves on an e-ink screen or with Android's animations off.
- A picture is scaled, cut to the width a swipe can show and washed once, when it is loaded, and kept in the graphics processor's memory. A swipe slides that one bitmap.

## On the Mac (2026-12-22)

Nicholas chose a command in the Mac app over a separate wallpaper app or a page on the web, with the Mac first.

- The command is Quicksilver Wallpaper, among the Mac's own commands, in both editions. It opens a window with the sheet's preview, dots, Okhsv field and hue strip, and the photo's blend and strength. The photo comes from a file. There is no tilt, live preview on the desktop, or ink: the Mac's picture is still.
- The colors and the washes are a Swift port, `AlchemyWallpaper` in AlchemyKit. `fixtures/wallpaper/golden.json` holds pictures drawn by the Kotlin, and both sides' tests are held to it, the Swift within one 8-bit step. The kept line has the same format as Android's; nothing syncs it.
- The picture is a Display P3 PNG at each display's pixels, set with `NSWorkspace.setDesktopImageURL`. That reaches a display's current Space alone, and macOS has no public call for all of them. Set on every Space, on at first, sets the others as they are entered, while Quicksilver runs.
- Another picture chosen in System Settings stops that. It is noticed on leaving System Settings, by the picture having changed on the same Space. A choice made there and followed by a change of Space before leaving is not noticed, nor is one made outside System Settings, such as Finder's Set Desktop Picture; turning Set on every Space off stops it in those cases.
- `--render-wallpaper <folder>` (Debug) draws the window offscreen and sets nothing.
- Not run yet: setting the picture on a Mac, changing Spaces with it, more than one display, and the App Sandbox, where macOS has to read the picture from the app's container.

## Standalone on the Mac (2026-12-22)

Nicholas then chose a standalone app with its settings, in [`apple/Wallpaper`](../../apple/Wallpaper/README.md). It is a macOS wallpaper extension, so the picture can move, and macOS offers it in System Settings. It rests on private API. Quicksilver's command is unchanged.
