# device_shield — Handover

**Updated:** 2026-12-10 · **Released:** 0.1.0 (`main`, PR #2, `b931712`) ·
**Docs branch:** `docs/wrap-up-0.1.0` (local, not pushed) · **In development:** 0.2.0

Written for a fresh session picking this up. Read this, then
[`plans/release-0.1.0.md`](plans/release-0.1.0.md).

## 1. Where things stand

**0.1.0 is published on pub.dev** (28 Sep 2026) and `release/0.1.0` is merged
to `main` via PR #2. Whether the docs site is deployed hasn't been checked.

**0.2.0 is in development** (owner decision, 2026-12-10). Vikas Kumar is the
only person working on the project. 0.2.0 covers all nine remaining modules
from the original initiative card: hook detection, app integrity,
developer options, overlay, clipboard, SSL pinning, secure storage,
biometrics and event logging. Some may ship as separate packages; that
isn't decided yet. Policy or rule engines (`onThreat` / profiles) stay out
of scope. Design documents so far:
[`plans/hook-detection-0.2.0.md`](plans/hook-detection-0.2.0.md) and
[`features/SSL_PINNING.md`](features/SSL_PINNING.md), both proposals.

Git notes:
- The repository lives at `/Users/vikaskumar/device_shield` (underscore).
  An older copy at `device-shield` (hyphen) was deleted; don't use that path.
- Fetch before branching, and branch from `origin/main`.
- Claude doesn't run git write commands unless asked (`CLAUDE.md`). The
  `.claude/hooks/git_guard.py` hook prompts for approval.

## 2. What 0.1.0 changed

- **New public API.** A static `DeviceShield` with `check()`, one method per
  check, `screenshots` / `screenRecordingChanges` streams, and
  `setScreenshotProtection` / `setAppSwitcherProtection`. It replaces the DI
  container, registries, policy/rule engine, cache, lifecycle state machine,
  profiles and permission manager (about 4,900 lines of Dart removed). The
  native channel contract is unchanged.
- **Signal weighting (F5).** `app/lib/src/signal_strengths.dart` gives each
  signal a strength. Detected = at least one strong signal or two medium
  ones. A test scans the Kotlin and Swift sources and fails if a native
  signal has no strength.
- **Android off the main thread (F2).** `DeviceShieldPlugin.respondInBackground`.
- **Android protection state.** Screenshot and app-switcher protection share
  `FLAG_SECURE` but are tracked separately. The flag is re-applied after
  configuration changes.
- **iOS screenshot protection (F4) reimplemented** at window level, with the
  secure layer found by its canvas view. **Blocking isn't verified yet**; it
  needs the owner's iPhone (`MANUAL_TEST_PLAN.md` §3).
- **Jailbreak on the iOS Simulator** now returns `notApplicable`. Before, it
  reported a jailbreak because the Simulator sees the host Mac's paths.
- **The example app** is a single screen showing every feature.
- **The integration test** runs every native check on a device.

## 3. Findings

| # | Finding | Status |
|---|---|---|
| F1 | Android 14+ crash on attach (`DETECT_SCREEN_CAPTURE`) | **Fixed and verified** on an API 37 emulator |
| F2 | Native checks block the UI thread | **Android fixed.** iOS still synchronous; the jailbreak check's `posix_spawn` + `waitpid` is the costly one |
| F3 | Unusable public API | **Replaced** by the 0.1.0 API |
| F4 | iOS screenshot protection reports success without working | **Reimplemented; awaiting physical iPhone test.** If it fails, return `supported: false` from `setScreenshotProtection` on iOS (Dart maps that to `ProtectionResult.unsupported`) |
| F5 | One weak signal = detected | **Fixed** by signal strengths |
| F6 | iOS mock location reads `CLLocationManager().location` without updates, so location signals rarely fire; no `isSimulatedBySoftware` | Open, on the roadmap |
| F7 | Android screen recording unsupported; Android 15 has a callback | Open, on the roadmap |
| F8 | Events don't carry detection results | **Obsolete.** Events were replaced by direct results |
| F9 | App Store review risk: `posix_spawn`, write to `/private/` | Open; documented on the iOS setup page |
| F10 | iOS example can't resolve its Swift package while the package folder is named `app` | Open. Flutter 3.44.8 / Xcode 27 bug that also reproduces with a fresh `flutter create --template=plugin`; apps depending on the plugin are unaffected. Build the example from a copy named `device_shield` (CI does). Renaming `app/` to `device_shield/` removes it |

## 4. Open work

1. **Owner's iPhone test** of screenshot protection (`MANUAL_TEST_PLAN.md`
   §3), then decide F4. If blocking fails, iOS returns `unsupported` and the
   docs, README and CHANGELOG say so (a 0.1.1 release).
2. Confirm the docs site is live (GitHub Pages → Source: GitHub Actions).
3. Physical-device runs, Android and iOS, if devices are available. The
   docs already say what's unverified.
4. 0.2.0: the nine modules above, plus F6 and F7, which are on the roadmap.
   F2 on iOS is still open.

Small cleanups:
- Both native plugins still register the legacy `device_shield` channel for
  the template's `getPlatformVersion`. Dart no longer uses it. Removing it
  touches the Kotlin, Swift and `RunnerTests` tests.
- The archived docs in `docs/plans` and `docs/reports` predate 0.1.0. See
  `docs/README.md`.

## 5. Running things

```bash
app/tool/check.sh                     # format, analyze, tests, all linters
cd app && flutter test                # 31 package tests
cd app/example && flutter test        # 2 widget tests
cd app/example && flutter test integration_test -d <device>   # real native checks
```

- **Kotlin tests:** `flutter build apk --debug` in `app/example`, then
  `./gradlew :device_shield:testDebugUnitTest` in `app/example/android` with
  `JAVA_HOME` set to Android Studio's JDK. 74 passing. In Claude Code, Gradle
  must run unsandboxed (Java ignores the sandbox proxy).
- **Android emulator:** `flutter emulators --launch Pixel_10_Pro`. Use a
  release APK for manual checks; a debug APK started outside `flutter run`
  can stall on the splash screen.
- **iOS:** build and test from a copy of `app/` named `device_shield` (F10).
- **Swift tests** still can't run from the CLI (`swift test` can't resolve
  UIKit/Flutter). They're linted, not executed.

Toolchain: Flutter 3.44.8, Xcode 27, ktlint 1.8.0, detekt 1.23.8,
SwiftLint 0.65.1.

## 6. Notes

- Keep the honesty standard. Docs and results say what was verified where;
  `MANUAL_TEST_PLAN.md` records negative results.
- `app/test/public_api_test.dart` guards the public surface. A type host apps
  need must be exported from `lib/device_shield.dart` **and** referenced
  there.
- Changing a signal's strength changes what users see as detected. Update the
  website's signals page in the same change.
