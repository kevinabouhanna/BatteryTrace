#!/bin/bash
# Builds, signs, notarizes and publishes a release from this Mac, where the
# Developer ID certificate and the notary sign-in are. See docs/RELEASING.md.
#
#   Scripts/release.sh build 0.9.3     tests, then build/BatteryTrace.dmg, signed and notarized
#   Scripts/release.sh publish 0.9.3   puts that disk image on GitHub as v0.9.3
#
# What's new comes from ReleaseNotes/<version>.md, which the pull request adds.
#
# Environment:
#   SIGN_IDENTITY    the Developer ID Application identity; the keychain's by default
#   NOTARY_PROFILE   the saved notarytool sign-in; home-control by default
set -euo pipefail
cd "$(dirname "$0")/.."
STEP=${1:?usage: release.sh build|publish VERSION}
VERSION=${2:?usage: release.sh build|publish VERSION}
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: '$VERSION' isn't a version like 0.9.3" >&2; exit 2; }
REPO=kevinabouhanna/BatteryTrace
APP="build/DerivedDataUniversal/Build/Products/Release/Battery Trace.app"
DMG=build/BatteryTrace.dmg
NOTES="ReleaseNotes/$VERSION.md"
# The commit the disk image was built from, and the image's own checksum.
STAMP=build/release-stamp

[ -f "$NOTES" ] || { echo "error: $NOTES is missing: say what's new there first" >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "error: there are uncommitted changes" >&2; exit 1; }
HEAD_SHA=$(git rev-parse HEAD)

case "$STEP" in
  build)
    if [ -z "${SIGN_IDENTITY:-}" ]; then
      SIGN_IDENTITY=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | sed -n 1p)
    fi
    [ -n "$SIGN_IDENTITY" ] || { echo "error: no Developer ID Application certificate in the keychain" >&2; exit 1; }
    export SIGN_IDENTITY NOTARY_PROFILE="${NOTARY_PROFILE:-home-control}"
    rm -f "$DMG" "$STAMP"
    make test
    make universal MARKETING_VERSION="$VERSION"
    stamped=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
    [ "$stamped" = "$VERSION" ] || { echo "error: asked for $VERSION, the app says $stamped" >&2; exit 1; }
    Scripts/sign-and-notarize.sh app "$APP"
    Scripts/make-dmg.sh "$APP"
    Scripts/sign-and-notarize.sh dmg "$DMG"
    echo "$VERSION $HEAD_SHA $(shasum -a 256 "$DMG" | cut -d' ' -f1)" > "$STAMP"
    echo "==> $DMG is ready: Battery Trace $VERSION, signed and notarized"
    ;;
  publish)
    # Only the image the build step made, from the commit that's on main now.
    [ -f "$STAMP" ] && [ -f "$DMG" ] || { echo "error: nothing built: run 'Scripts/release.sh build $VERSION' first" >&2; exit 1; }
    [ "$(cat "$STAMP")" = "$VERSION $HEAD_SHA $(shasum -a 256 "$DMG" | cut -d' ' -f1)" ] \
      || { echo "error: $DMG isn't $VERSION built from this commit: build it again" >&2; exit 1; }
    git fetch -q origin main
    [ "$(git rev-parse origin/main)" = "$HEAD_SHA" ] || { echo "error: this commit isn't the newest main" >&2; exit 1; }
    # gh ignores --target when the tag is already there, wherever it points.
    tags=$(git ls-remote --tags origin "refs/tags/v$VERSION")
    [ -z "$tags" ] || { echo "error: the tag v$VERSION already exists: use the next version" >&2; exit 1; }
    xcrun stapler validate -q "$DMG"
    body=$(mktemp)
    trap 'rm -f "$body"' EXIT
    {
      cat "$NOTES"
      cat <<'NOTE'

### Installing

For macOS 14 or later, on Apple silicon or Intel.

Download **BatteryTrace.dmg** below, open it, and drag Battery Trace into
**Applications**. It is signed with a Developer ID and notarized by Apple. Look
for the ⚡︎ reading in your menu bar.

### Updating

**Check for Updates…** in Battery Trace's right-click menu says when there's a
new version. Download it and drag Battery Trace into Applications again,
choosing **Replace**. Your settings and history stay.

---
NOTE
    } > "$body"
    gh release create "v$VERSION" "$DMG" -R "$REPO" --target "$HEAD_SHA" \
      --title "v$VERSION" --notes-file "$body" --generate-notes
    ;;
  *)
    echo "usage: release.sh build|publish VERSION" >&2
    exit 2 ;;
esac
