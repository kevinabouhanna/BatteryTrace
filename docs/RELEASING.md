# Releasing

Releases are built, signed and published from the maintainer's Mac, where the
Developer ID certificate and the notary sign-in are. Neither is on GitHub.

## Cutting a release

1. In a pull request, add `ReleaseNotes/<version>.md` with a **What's new in
   X.Y.Z** heading. The app's **Check for Updates…** shows that section, so
   keep it short.
2. Once it's merged, from an up-to-date `main`:

   ```sh
   Scripts/release.sh build 0.9.3
   Scripts/release.sh publish 0.9.3
   ```

**build** runs the tests, builds the universal app with that version, signs and
notarizes it, packages `build/BatteryTrace.dmg`, and signs and notarizes that
too. Nothing is public yet, so this is the moment to try the disk image.

**publish** puts that same disk image on GitHub as `v<version>` and makes the
tag. It refuses an image built from any commit but the newest `main`.

Then change the version on the website (`index.html` on `gh-pages`).

## Signing and notarization

`Scripts/sign-and-notarize.sh` does both, in this order:

- **The app:** every helper executable, then the app, with the hardened
  runtime and a secure timestamp. No entitlements: the Release build's
  `get-task-allow` is dropped, which notarization requires. Then a zip goes to
  `notarytool`, and the ticket is stapled to the app.
- **The disk image:** built from the stapled app, then signed, notarized and
  stapled itself.

It uses the keychain's Developer ID Application certificate (`SIGN_IDENTITY`
picks another) and a saved `notarytool` sign-in (`NOTARY_PROFILE`), made once
with `xcrun notarytool store-credentials`.

To try the signing without notarizing:

```sh
make universal
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARIZE=0 \
  Scripts/sign-and-notarize.sh app "build/DerivedDataUniversal/Build/Products/Release/Battery Trace.app"
```

## Checks

`make ci` runs what a pull request has to pass: the tests, both builds, and
the smoke test, which opens the app in a throwaway VM where `mac-vm` is
installed.
