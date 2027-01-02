# One editor on the iPhone, Android and the web

Nicholas asked on 2026-12-28 for snap points and values on the sliders, for redraws that don't hold up a drag, and for the iPhone's editor ([#36](https://github.com/arfct/wallpaper/pull/36)) on Android and the web. `apple/Wallpaper/Phone/` is the reference for both.

## Sliders

Each slider has its value beside it, as a whole percentage in digits of one width, so nothing moves as it changes. A thumb within 3% of the slider's length of a stop goes to the stop. A phone ticks as it does. The stops are marked on the track.

| Slider | Range | Stops |
|---|---|---|
| Photo strength, texture depth, highlight strength | 0 to 100% | 0, 25, 50, 75, 100 |
| Texture size | 50 to 200% | 50, 100, 150, 200 |
| Image blur | 0 to 200% | 0, 50, 100, 150, 200 |
| Curve amount | -100 to 100% | -100, -50, 0, 50, 100 |

- A negative curve is concave, and is shown with a minus. A screen reader says "50% concave".
- Only a finger or pointer on a slider snaps. A keyboard or screen reader moves by whole steps, and a drag on the preview doesn't snap.
- A value between stops is kept as a whole percentage.

## Drawing while a finger is down

1. A touch changes the editor's state and asks for a drawing. It never waits for one, and no drawing, photo reading or saving is on the thread that handles touches.
2. One rough drawing is under way at a time, and one is waiting. A newer look replaces the one waiting.
3. A rough drawing under way finishes and is shown. Stopping each one for the next would show nothing until the finger stopped.
4. The drawing at every pixel starts once the changes pause for 150 ms. The next touch stops it part way.
5. A drawing that arrives after a newer one is dropped.

## The editor

- The wallpaper is drawn small in the display's shape and corners, on black. Under it are a row for the selected effect and the effects: Color, Image, Texture, Bend, Lighting. An effect that is off is dimmed, and choosing it turns it on. The switch on its row turns it off and on again as it was, and the row stays, dimmed, while it is off (Nicholas).
- Color's row has the kind of gradient, Swap and Random. The middle color is moved by its dot on the preview, and has no slider. With a photo there is a second row, the blend and its strength, because the blend is how the colors lie over the photo. A blend starts at 100%, and Fade at 50% (Nicholas, 2026-12-29).
- The blends are named for what they do, in this order: Recolor (was Duotone), Darken (Multiply), Lighten (Screen), Soft (Soft light), Bold (Hard light), Tint (Color) and Fade (Blend). Their keys in a kept wallpaper don't change, so `tint` is Fade and `color` is Tint.
- Image's row chooses the photo: a button for each place one can come from (Photos and Files on the iPhone and Mac, the camera too on Android, one button on the web), and has the switch. A second row has Blur, which is dimmed until there is a texture.
- On the preview, the colors have their dots and the picker beside them. With an effect selected, a drag or pinch changes it: a texture's size, a curve's bend, where the light is, the photo's place, size and turn. A pinch turns the photo as the fingers turn, and holds it within 4 degrees of upright or a quarter turn. The photo always covers, so a turn can make it larger.
- Reset puts back the wallpaper a new install has. It asks first on the iPhone, Mac and web, which save as they go. On Android only Apply keeps it, so it doesn't ask.
- The iPhone and Android can save a picture to Photos each time the wallpaper is set or applied. It is off at first.
- A button fills the display with the preview, with the controls on a sheet over it.

Android keeps its live wallpaper, tilt-lighting and parallax. Its check sets the wallpaper, with no shortcut to set up. Quicksilver kept `WallpaperSheet`, with the new sliders, until 2026-12-30, when Nicholas chose this editor for it too. An app can give the editor a picture of its own screen (`WallpaperEditor.overlay`), as Quicksilver does with Home, to judge the wallpaper under it.

The web keeps Download and the picture's size, which the preview takes its shape from. On a wide window the controls are centered under the preview.

The Mac's window has the web's wide layout, with the iPhone's preview and controls. Its check opens System Settings, since a change is on the desktop as soon as it is made. A sun button has Light and Dark, and Motion is a sixth effect, because only the Mac's wallpaper moves.

## Where the light and photo are

Android and the web can't move either yet, so their kits get the iPhone's: `Spec.light` with `Lamp` in `WallpaperTexture.swift`, and `Place` in `WallpaperPicture.swift`. A wallpaper with neither draws as it does now, and the fixtures that exist don't change.

The wallpaper's line doesn't hold them, because an app that reads a word it doesn't know refuses the whole line. Android keeps them beside the line, as the iPhone does. The web adds `&light=x,y` to its address after the line.
