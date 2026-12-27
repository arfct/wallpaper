# CLAUDE.md

This repo follows the Artifact Primer: https://github.com/arfct/ops/tree/main/primer

`README.md` says what is where. Plans go in `docs/plans/`.

- `android/wallpaper-core` and `android/wallpaperkit` are copied into arfct/alchemy as they are. Keep Quicksilver out of them: what an app decides goes through `OwnWallpaper.Host`.
- A kept wallpaper outlives an update. Don't change what `ColorWallpaper.read` accepts, the files under `wallpaper/`, or the preference keys without reading the old ones too.
