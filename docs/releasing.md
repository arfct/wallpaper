# Releasing

`scripts/release.sh` builds and sends out the Android and Mac apps. [Xcode Cloud](#iphone-and-ipad) does the iPhone and iPad app. The web is separate: the "Deploy web" workflow.

| Command | Goes to |
|---|---|
| `scripts/release.sh android` | Play, internal testing |
| `scripts/release.sh mac --notes FILE` | GitHub Releases, and every Mac copy through Sparkle |
| `scripts/release.sh mac --channel beta --notes FILE` | the same, for copies with Beta Updates on |

Add `--dry-run` to build and sign without sending anything to testers. It leaves the result in `dist/`. A Mac dry run still submits the app to Apple's notary service.

A release stops when the tree has uncommitted changes, when the commit's checks haven't all passed, and when the build isn't higher than the newest one published. Android and the Mac's stable channel release only from `main`. The [Primer](https://github.com/arfct/ops/blob/main/primer/deployment.md) says who may release.

## Versions

- The version people see is `MARKETING_VERSION` in `apple/Wallpaper/project.yml`, for all three apps.
- The build number is `main`'s commit count, and nothing is committed for a release. A branch adds its own commits after a period: `18.3` is three commits past `main`'s 18.
- `WallpaperCommit` in the Mac app's `Info.plist` names the commit.
- The iPhone and iPad app is the exception: Xcode Cloud numbers its builds itself, from 30, and its build record names the commit.

## iPhone and iPad

Each push to `main` that changes `apple/` starts the `iOS` workflow in Xcode Cloud. It archives the `WallpaperPhone` scheme, uploads it to App Store Connect, and gives it to the `Internal` TestFlight group. To build another branch, start the workflow by hand in App Store Connect.

- `apple/Wallpaper/ci_scripts/ci_post_clone.sh` generates the Xcode project, which isn't in git.
- `apple/Wallpaper/Package.resolved` pins the package versions. After changing a package in `project.yml`, build once and copy the new file from the generated project, or the cloud build fails.
- The workflow pins its Xcode version. Change it in App Store Connect.
- `scripts/release.sh ios` still builds from a Mac, but it stops while `main`'s commit count is below Xcode Cloud's newest build. `--dry-run` works.

## The releasing Mac

It needs Xcode signed in to the team, XcodeGen, fastlane, `gh`, JDK 21 and the Android SDK. Set `JAVA_HOME` and `ANDROID_HOME`, and have the JDK's `bin` on the path.

Keys, accounts and the one-time setup in each store are in [arfct/internal](https://github.com/arfct/internal/blob/main/projects/wallpaper/docs/releasing.md), which only members can open. Without the keys, everything still builds; nothing can be signed for release.

## Mac

Updates use [Sparkle](https://sparkle-project.org). The app checks once a day while it is open, and installs what it finds when its window closes, because that quits it. Only a build from `release.sh` updates itself; one built by hand has no `WallpaperCommit` and shows no Updates menu.

- The appcast is `https://arfct.github.io/wallpaper/appcast.xml`, served by GitHub Pages from the `gh-pages` branch. Its zips are on GitHub Releases.
- `https://github.com/arfct/wallpaper/releases/latest/download/Artifact-Wallpaper.zip` is the newest stable build.
- Notes are Markdown, written for the people who install it. Sparkle's update window and the GitHub release show them.
- To try an update from another appcast, open the app with `--args -UpdateFeed URL`.

The Mac app can't go to the Mac App Store ([why](../apple/Wallpaper/README.md#limits)).
