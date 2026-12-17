# Changelog

All notable changes to this package are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the package
follows [Semantic Versioning](https://semver.org/). Until 1.0.0, minor
versions may contain breaking changes.

## 0.2.0 - 2026-12-17

### Breaking changes

- **Android API 23.** The minimum Android version is now API 23 (Android
  6.0), up from 21. The Play Integrity library and the Play services
  libraries it uses require it.
- **`CheckType`** has two new values, `hooking` and `developerOptions`. An
  exhaustive `switch` over `CheckType` needs cases for them.
- **`SecurityReport`** has a new required field, `hooking`. `check()` now
  runs the hook check too, so `anyDetected`, `anyFailed` and `detections`
  include it.

### Added

- **Runtime hook detection.** `DeviceShield.checkHooking()` detects Frida,
  Xposed / LSPosed and Substrate-family frameworks on Android and iOS. It's
  string matching, so renamed or hidden frameworks can evade it. Run it at
  sensitive moments, because Frida can attach at any time.
- **Developer options detection.** `DeviceShield.checkDeveloperOptions()`
  (Android) reports whether developer options, USB debugging or wireless
  debugging are on. It isn't part of `check()` or `SecurityReport`, because
  many legitimate users have them on.
- **Screen recording detection on Android 15+.** `isScreenRecorded()` and
  `screenRecordingChanges` now work there. Only recorders that use
  `MediaProjection` are reported.
- **Overlay protection.** `DeviceShield.setOverlayProtection` (Android)
  drops taps made through other apps' windows and, on Android 12+, hides
  those windows. `DeviceShield.obscuredTouches` fires when such a tap
  reaches the app.
- **Sensitive copy.** `DeviceShield.copySensitive(text, clearAfter:)` copies
  text and removes it after a delay, only if it's still on the clipboard.
  iOS keeps it off other devices; Android 13+ hides the preview.
- **Secure storage.** `DeviceShield.secureStorage` keeps strings under an
  Android Keystore key (AES-256-GCM) or in the iOS Keychain (this device
  only). Failures throw `SecureStorageException`.
- **Biometric authentication.** `authenticateWithBiometrics()` and
  `biometricAvailability()`, on Android 9+ and iOS. iOS apps need
  `NSFaceIDUsageDescription` for Face ID. A missing one is reported instead
  of letting iOS terminate the app.
- **App integrity.** `requestPlayIntegrityToken()` (Play Integrity Standard
  API) and `appAttest` (App Attest keys, attestations and assertions) return
  an `IntegrityResult` for your server to verify. Tested up to the error
  paths only; no real token has been obtained yet.
- **Security events.** `DeviceShield.events` streams every check result,
  protection change, biometric result, screenshot, recording change and
  obscured tap as a sealed `SecurityEvent`. The SDK keeps and sends nothing.

### Fixed

- iOS `setScreenshotProtection` no longer reports `applied` for a window that
  isn't on screen.

### Platform notes

- Android: adds the `com.google.android.play:integrity` dependency and three
  normal permissions that show no prompt: `HIDE_OVERLAY_WINDOWS`,
  `DETECT_SCREEN_RECORDING` and `USE_BIOMETRIC`.
- Verified on an Android 17 emulator and the iOS 26.5 Simulator only, not on
  physical devices.

## 0.1.0 - 2026-09-28

First release.

### Added

- **Device checks.** Root (Android), jailbreak (iOS), emulator / simulator,
  debugger and mock-location detection, through `DeviceShield.check()` or
  one method per check.
- **Weighted evidence.** Every result lists the signals that fired, each with
  a strength. A check is detected with at least one strong signal or two
  medium ones. Weak signals (common on custom ROMs, emulators and debug
  builds) never decide the result on their own.
- **Explicit outcomes.** A check that can't run returns `CheckStatus.failed`;
  nothing throws. A check that doesn't exist on the platform returns
  `CheckStatus.notApplicable`, including jailbreak detection on the iOS
  Simulator.
- **Screen events.** `DeviceShield.screenshots` (Android 14+ and iOS), and
  `DeviceShield.screenRecordingChanges` / `isScreenRecorded()` (iOS).
- **Screen protection.** `setScreenshotProtection` and
  `setAppSwitcherProtection`. On Android both use `FLAG_SECURE`, tracked
  separately and re-applied after configuration changes. iOS screenshot
  protection is experimental until verified on a device.

### Platform notes

- Android checks run on a background thread.
- Android 14+: the plugin declares `DETECT_SCREEN_CAPTURE`, required for
  screenshot detection.
- Minimum Android API 21, iOS 15.0.
