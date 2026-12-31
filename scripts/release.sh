#!/bin/sh
# Builds Artifact Wallpaper and sends it out. docs/releasing.md has the rest.
#
#   scripts/release.sh ios      [--dry-run]   TestFlight
#   scripts/release.sh android  [--dry-run]   Play internal testing
#   scripts/release.sh mac      [--channel stable|beta] [--notes FILE] [--dry-run]
#                                             a notarized zip on GitHub Releases, and
#                                             the Sparkle appcast on gh-pages
#
# --dry-run builds and signs the same thing, into dist/, and sends nothing to
# testers. For the Mac that includes Apple's notary service.
#
# The build number is scripts/build-number.sh's, so nothing is committed for a
# release. A release stops on uncommitted changes, a commit whose checks haven't
# all passed, and a build no higher than the newest one published. Android and
# the Mac's stable channel release only commits on main.
#
# Runs on a Mac set up as docs/releasing.md says.
set -eu

usage() { sed -n '4,8p' "$0" | cut -c3- >&2; exit 2; }
fail() { echo "error: $*" >&2; exit 1; }

[ $# -ge 1 ] || usage
platform=$1; shift
case "$platform" in ios|android|mac) ;; *) usage ;; esac
channel=stable notes= dry=
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1; shift ;;
    --channel) [ "$platform" = mac ] && [ $# -ge 2 ] || usage; channel=$2; shift 2 ;;
    --notes) [ "$platform" = mac ] && [ $# -ge 2 ] || usage; notes=$2; shift 2 ;;
    *) usage ;;
  esac
done
case "$channel" in stable|beta) ;; *) usage ;; esac
if [ -n "$notes" ]; then
  grep -q '[^[:space:]]' "$notes" || fail "no release notes in $notes"
  notes=$(cd "$(dirname "$notes")" && pwd)/$(basename "$notes")
elif [ "$platform" = mac ] && [ -z "$dry" ]; then
  fail "a Mac release needs --notes FILE, written for the people who install it"
fi

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
repo=arfct/wallpaper
team=TVA9Z8LD95
git fetch -q origin main
head=$(git rev-parse HEAD)
build=$(scripts/build-number.sh)
version=$(sed -nE 's/^ *MARKETING_VERSION: "([0-9.]+)"$/\1/p' apple/Wallpaper/project.yml)
[ -n "$version" ] || fail "no MARKETING_VERSION in apple/Wallpaper/project.yml"
on_main=
if git merge-base --is-ancestor "$head" origin/main; then on_main=1; fi

if [ -z "$dry" ]; then
  [ -z "$(git status --porcelain --untracked-files=no)" ] || fail "uncommitted changes; a release must be a commit"
  if [ -z "$on_main" ]; then
    [ "$platform" != android ] || fail "HEAD isn't on main; versionCode is one integer, so a branch build isn't uploaded"
    [ "$platform$channel" != macstable ] || fail "HEAD isn't on main; release a branch with --channel beta"
  fi
  checks=$(gh api "repos/$repo/commits/$head/check-runs?per_page=100" \
    -q '.check_runs[] | "\(.conclusion // .status) \(.name)"') || fail "couldn't read the checks of $head"
  [ -n "$checks" ] || fail "$head has no checks; push it and wait for them"
  if echo "$checks" | grep -Ev '^(success|skipped|neutral) ' >&2; then fail "the checks above haven't passed on $head"; fi
fi

# 0 when build number $1 is higher than $2, comparing each part as a number.
higher() {
  awk -v a="$1" -v b="$2" 'BEGIN { n = split(a, x, "."); m = split(b, y, "."); if (m > n) n = m
    for (i = 1; i <= n; i++) { if (x[i] + 0 > y[i] + 0) exit 0; if (x[i] + 0 < y[i] + 0) exit 1 }
    exit 1 }'
}
newer_than() {
  higher "$build" "$1" || fail "build $build isn't higher than $2's $1"
}

echo "$platform $version ($build) from $(git rev-parse --short HEAD)"
mkdir -p dist
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [ "$platform" = android ]; then
  [ -f android/keystore/keystore.properties ] || fail "no android/keystore/keystore.properties; the bundle would be unsigned"
  (cd android && ./gradlew -q :app:bundleRelease -PversionCode="${build%%.*}")
  aab=$root/dist/artifact-wallpaper-$version-${build%%.*}.aab
  cp android/app/build/outputs/bundle/release/app-release.aab "$aab"
  jarsigner -verify "$aab" | grep -q '^jar verified' || fail "$aab isn't signed"
  echo "$aab"
  [ -z "$dry" ] || exit 0
  cd android && exec fastlane internal aab:"$aab" build:"$build"
fi

# Apple platforms. Both archive with the build number and the commit on the
# command line, and Xcode's signed-in account does the signing.
packages=$root/apple/Wallpaper/build/packages
archive=$work/Wallpaper.xcarchive
export_options() {
  plutil -create xml1 "$work/export.plist"
  plutil -insert method -string "$1" "$work/export.plist"
  plutil -insert destination -string "$2" "$work/export.plist"
  plutil -insert signingStyle -string automatic "$work/export.plist"
  plutil -insert teamID -string "$team" "$work/export.plist"
  # Xcode would otherwise replace a number App Store Connect already has.
  plutil -insert manageAppVersionAndBuildNumber -bool false "$work/export.plist"
}
archive() {
  (cd apple/Wallpaper && xcodegen generate --quiet)
  xcodebuild -quiet -project apple/Wallpaper/ArtifactWallpaper.xcodeproj -scheme "$1" -configuration Release \
    -destination "generic/platform=$2" -archivePath "$archive" -clonedSourcePackagesDirPath "$packages" \
    CODE_SIGN_STYLE=Automatic CURRENT_PROJECT_VERSION="$build" WALLPAPER_COMMIT="$head" \
    -allowProvisioningUpdates archive
}
# An app whose extension or App Clip has another number is refused by the App Store, and by macOS's extension registry.
check_numbers() {
  find "$1" -name Info.plist \( -path '*/Artifact Wallpaper.app/Info.plist' -o -path '*/Artifact Wallpaper.app/Contents/Info.plist' -o -path '*.appex/*' -o -path '*/AppClips/*.app/Info.plist' \) | while read -r plist; do
    got=$(plutil -extract CFBundleVersion raw "$plist")
    [ "$got" = "$build" ] || fail "$plist is numbered $got, not $build"
  done
}

if [ "$platform" = ios ]; then
  if [ -z "$dry" ]; then
    latest=$(python3 scripts/asc-latest-build.py com.artifact.wallpaper)
    newer_than "$latest" "App Store Connect"
  fi
  archive WallpaperPhone iOS
  check_numbers "$archive"
  if [ -n "$dry" ]; then
    export_options app-store-connect export
  else
    export_options app-store-connect upload
  fi
  out=$root/dist/ios-$version-$build
  rm -rf "$out"
  xcodebuild -quiet -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/export.plist" \
    -exportPath "$out" -allowProvisioningUpdates
  if [ -n "$dry" ]; then echo "$out"; else echo "uploaded $version ($build) to App Store Connect"; fi
  exit 0
fi

# Mac
git_dir=$(git rev-parse --absolute-git-dir)
site=$work/site
mkdir "$site"
# The appcast as published. The branch doesn't exist before the first release;
# any other failure stops here, since publishing without it drops its items.
parent=
if git ls-remote --exit-code --heads origin gh-pages >/dev/null 2>&1; then
  git fetch -q origin gh-pages
  parent=$(git rev-parse FETCH_HEAD)
  git archive "$parent" | tar -x -C "$site"
elif [ $? -ne 2 ]; then
  fail "couldn't read gh-pages from origin"
fi
if [ -z "$dry" ] && [ -f "$site/appcast.xml" ]; then
  for published in $(sed -nE 's/.*<sparkle:version>([0-9.]+)<.*/\1/p' "$site/appcast.xml"); do
    newer_than "$published" "the appcast"
  done
fi

archive ArtifactWallpaper macOS
check_numbers "$archive"
export_options developer-id upload
xcodebuild -quiet -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/export.plist" \
  -exportPath "$work/upload" -allowProvisioningUpdates >"$work/export.log" 2>&1 || { cat "$work/export.log" >&2; exit 1; }
# Until the notary service has answered, the export reports the archive as
# still processing. Ten minutes, then this fails rather than hangs.
tries=0
until xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$work/notarized" \
    -allowProvisioningUpdates >"$work/notary.log" 2>&1; do
  tries=$((tries + 1))
  [ "$tries" -lt 40 ] || { cat "$work/notary.log" >&2; fail "no notarization ticket after 10 minutes"; }
  sleep 15
done
app="$work/notarized/Artifact Wallpaper.app"
xcrun stapler validate -q "$app"
spctl --assess --type execute "$app"
codesign --verify --deep --strict "$app"

tag=v$version-$build
mkdir "$work/release"
# One name in every release, so releases/latest/download/Artifact-Wallpaper.zip is always the newest stable one.
zip=$work/release/Artifact-Wallpaper.zip
# Without these flags ditto stores extended attributes as ._ entries, which some
# unzip tools leave in the bundle, breaking its signature.
ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"

# generate_appcast adds the zip to the published appcast, signed with this app's
# own Sparkle key. It refuses a key that isn't the public one in the app.
# generate_keys made the keychain item, and reads it without the dialog the
# other tools would wait on.
sparkle=$packages/artifacts/sparkle/Sparkle/bin
(umask 077; "$sparkle/generate_keys" --account wallpaper -x "$work/sparkle.key" >/dev/null)
[ ! -f "$site/appcast.xml" ] || cp "$site/appcast.xml" "$work/release/"
[ -z "$notes" ] || cp "$notes" "$work/release/Artifact-Wallpaper.md"
[ "$channel" = stable ] || set -- --channel "$channel"
"$sparkle/generate_appcast" --ed-key-file "$work/sparkle.key" --embed-release-notes --maximum-deltas 0 "$@" \
  --download-url-prefix "https://github.com/$repo/releases/download/$tag/" \
  --link https://wallpaper.fyi "$work/release"
rm -f "$work/sparkle.key"
grep -q "releases/download/$tag/Artifact-Wallpaper.zip.*edSignature\|edSignature.*releases/download/$tag/" "$work/release/appcast.xml" \
  || fail "the appcast has no signed item for $tag"

out=$root/dist/mac-$version-$build
rm -rf "$out"
mkdir "$out"
cp "$zip" "$work/release/appcast.xml" "$out/"
echo "$out"
[ -z "$dry" ] || exit 0

# The release first: the appcast names its zip.
[ "$channel" = stable ] && latest=--latest || latest=--prerelease
gh release create "$tag" "$zip" --repo "$repo" --target "$head" --title "Artifact Wallpaper $version ($build) for Mac" \
  --notes-file "$notes" "$latest"

cp "$work/release/appcast.xml" "$site/"
touch "$site/.nojekyll" # Pages would otherwise run the files through Jekyll.
export GIT_INDEX_FILE="$work/index" # The checkout's own index is left alone.
(cd "$site" && git --git-dir="$git_dir" --work-tree=. add -A)
commit=$(git commit-tree "$(git write-tree)" ${parent:+-p "$parent"} -m "Artifact Wallpaper $version ($build), $channel")
git push -q origin "$commit:refs/heads/gh-pages"
echo "published $tag on $channel"
