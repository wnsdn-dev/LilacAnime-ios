# LilacAnime-ios Agent Notes

## Standing rules

- **Whenever an IPA is built, copy it to iCloud Drive**: `~/Library/Mobile Documents/com~apple~CloudDocs/` (naming so far: `LilacAnime-<version>-<build>.ipa`). Do this without being asked each time.

## Project shape

- KMP `shared/` (Kotlin Multiplatform) + SwiftUI `iosApp/` — the Android port was retired in Dec 2026 (commit `ee8ef11`); there is no androidApp anymore.
- `iosApp/project.yml` is the xcodegen source of truth (the .xcodeproj is generated, gitignored). Version source: `iosApp/version.txt` + `iosApp/revision.txt` + `iosApp/baseline.txt`, checked by `python3 iosApp/scripts/version.test.py`.
- Deployment target iOS 16.0.

## Verification commands

- shared tests: `JAVA_HOME=/opt/homebrew/opt/openjdk@17 sh gradlew :shared:jvmTest` (macOS has no system Java; gradle always needs JAVA_HOME).
- iOS build: `cd iosApp && xcodebuild -project LilacAnime.xcodeproj -scheme LilacAnime -configuration Debug -derivedDataPath build/DerivedData -destination "platform=iOS Simulator,id=200062F9-7856-409D-A966-C9D9E9F1EBAE" build CODE_SIGNING_ALLOWED=NO` (takes minutes; the KMP framework phase now falls back to Homebrew's JDK itself).
- After editing `project.yml`, regenerate with `xcodegen generate` in `iosApp/`.

## Environment gotchas

- The default booted simulator is a broken dual-display "iPhone Duo"; use simulator id `200062F9-7856-409D-A966-C9D9E9F1EBAE` for builds and screenshots, and `--display` for `simctl io ... screenshot`.
- `xcrun simctl launch --console-pty` blocks the shell — launch without it.
- `.gradle/` lock files show as modified in git status — never commit them.
- ipa packaging = ditto the device `.app` into `Payload/LilacAnime.app`, zip, verify arm64 Mach-O + iPhoneOS platform. IPAs are unsigned (sideloading with AltStore/Sideloadly re-signs them).
