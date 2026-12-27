---
title: Artifact Wallpaper
date: 2026-12
status: wip
category: product
tags:
  - android
  - macos
media:
  - src: three-wallpapers.png
    caption: "The Android sheet open over three wallpapers: a gradient from orange through pink to violet, a photo in Duotone and a gradient in blue"
    alt: Three phone screens side by side on pale grey. The first runs from orange at the top through pink to violet, the second is a mountain range in orange and violet, the third runs from pale to deep blue. A white sheet at the bottom of each holds a small copy of the wallpaper with three dots on it, a square color field and a rainbow strip
  - src: duotone.png
    caption: Ansel Adams's The Tetons and the Snake River (1942, public domain, National Archives) in Duotone, its lightness mapped onto the three colors dotted on the preview
    alt: A phone screen filled by a photograph of snow-covered peaks under cloud, printed in pale yellow, orange and violet. On a white sheet below, a small copy of the photograph carries a pale yellow dot, a red dot and a navy dot, beside a yellow color field, a rainbow strip and a slider marked Strength at its right end
  - src: gradient.png
    caption: A gradient with a middle color, the third dot on the preview, and the Okhsv field on the top color's hue
    alt: A phone screen filled from orange at the top through pink to violet at the bottom. On a white sheet below, a small copy of the gradient carries an orange, a pink and a violet dot, beside a field that runs from white at its top left to orange at its top right and black along its bottom, above a rainbow strip
credits: [alcor]
unconfirmed: [date, status, category, tags, media]
---

Each line of one color in an Artifact Wallpaper gradient is an arc that sags at the sides, because the gradient is a circle twice the screen's width across that slides from the bottom edge to the top, as light rakes down a wall. The colors are chosen and mixed in OKLCH and drawn in Display P3. Every channel of every pixel then gets its own noise before it is rounded, so the steps between neighboring values never line up into bands. The construction is gradient.bitty.site's.

The images show the sheet that edits the wallpaper on Android, which dims nothing behind it and redraws the wallpaper there as the colors change. At the sheet's left is the wallpaper drawn small, with a dot for its top color and a dot for its bottom, which is the top color again, an automatic darker shade of it, or a color chosen for it. A chosen bottom puts a third dot between the two for a middle color, and the gradient bends through that color with no corner. Beside the preview is a field for one hue, laid out as Björn Ottosson's Okhsv over Display P3 with white at its top left, the hue's purest color at its top right and black along its bottom. A photo takes the same colors by one of seven blends. Duotone stretches the photo's lightness between its own 1st and 99th percentiles and maps it onto the two colors, the darker one to the shadows; a middle color makes it a tritone.

On Android it is a live wallpaper. Waking the screen slides it up and brings it to full brightness over 900 milliseconds, and with Tilt-lighting on the gradient's center moves toward the side of the phone tipped down. The gradient's center and brightness move and its colors do not, so the noise stays where it is and nothing shimmers.

Artifact Wallpaper began in December 2026 inside Quicksilver for Android, which embeds it, and became a repository of its own on the 26th. A Mac app adds a row of tiles to the Wallpaper pane of System Settings: Custom, and the presets Ink, Paper, Clay, Ocean, Fern and Berry, which are gradient.bitty.site's six colors, each over its automatic darker shade. A tile stays still, drifts or turns through the hues. The Mac's colors and washes are a Swift port, and 22 pictures drawn by the Kotlin hold the Swift to within one 8-bit step of them. Neither the Android app nor the Mac one has a public release.

Kotlin and Compose for Android; Swift for the Mac. 2026.
