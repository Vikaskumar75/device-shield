# Changelog

All notable changes to this package are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the package
follows [Semantic Versioning](https://semver.org/). Until 1.0.0, minor
versions may contain breaking changes.

## 0.2.0 (unreleased)

### Breaking
- The minimum Android version is now API 23 (Android 6.0), up from 21. The
  Play Integrity library and the Play services libraries it uses require it.
- `CheckType` has two new values, `hooking` and `developerOptions`. An
  exhaustive `switch` over `CheckType` needs cases for them.
- `SecurityReport` has a new required field, `hooking`, and `check()` now
  runs the hook check too.

### Detection
- `DeviceShield.checkHooking()` detects Frida, Xposed / LSPosed and
  Substrate-family hooking frameworks on Android and iOS. It's string
  matching, so renamed or hidden frameworks can evade it; run it at
  sensitive moments, because Frida can attach at any time.
- `DeviceShield.checkDeveloperOptions()` (Android) reports whether developer
  options, USB debugging or wireless debugging are on. Not applicable on iOS.
  It isn't part of `check()` or `SecurityReport`, because developer options
  are on for many legitimate users.
- Screen recording detection on Android 15+: `isScreenRecorded()` and
  `screenRecordingChanges` now work there, using the platform's
  screen-recording callback. The plugin declares the normal
  `DETECT_SCREEN_RECORDING` permission. Only recorders that use
  `MediaProjection` are reported.

### Screen
- `DeviceShield.setOverlayProtection` (Android) protects against tapjacking:
  taps through other apps' windows are dropped, and on Android 12+ other
  apps' overlay windows are hidden. The plugin now declares the normal
  `HIDE_OVERLAY_WINDOWS` permission.
- `DeviceShield.obscuredTouches` (Android) fires when a tap reaches the app
  through another app's window.

### Clipboard
- `DeviceShield.copySensitive(text, clearAfter:)` copies text and removes it
  after a delay, only if it's still on the clipboard. iOS uses the
  pasteboard's expiry and keeps the item off other devices; Android marks the
  clip sensitive (preview hidden on Android 13+).

### Storage
- `DeviceShield.secureStorage` stores strings encrypted: AES-256-GCM under
  an Android Keystore key, and the iOS Keychain (this device only). Failures
  throw `SecureStorageException` with a `SecureStorageError`. This is the
  first SDK feature that stores data.

### Authentication
- `DeviceShield.authenticateWithBiometrics()` shows the system biometric
  prompt (`BiometricPrompt` on Android 9+, LocalAuthentication on iOS) and
  returns a `BiometricResult`. `biometricAvailability()` says whether it can
  succeed. Android declares `USE_BIOMETRIC`; iOS apps that support Face ID
  need `NSFaceIDUsageDescription`, and the SDK reports a missing one instead
  of letting iOS terminate the app.

### Events
- `DeviceShield.events` streams every check result, protection change,
  biometric result, screenshot, screen-recording change and obscured tap as
  a sealed `SecurityEvent`. The SDK keeps and sends nothing; events with no
  listener are dropped.

### App integrity
- `DeviceShield.requestPlayIntegrityToken()` gets a Play Integrity token
  (Standard API) for your server to verify. Adds the
  `com.google.android.play:integrity` dependency.
- `DeviceShield.appAttest` generates App Attest keys, attestations and
  assertions on iOS devices for your server to verify.
- Results are an `IntegrityResult`: `IntegritySuccess` or
  `IntegrityFailure` with an `IntegrityError`. Calls never throw except on
  invalid arguments.

## 0.1.0

First release.

### Detection
- Root (Android), jailbreak (iOS), emulator / simulator, debugger and mock
  location checks, through `DeviceShield.check()` or one method per check.
- Every result lists the signals that fired, each with a strength. A check is
  detected with at least one strong signal or two medium ones. Weak signals
  (common on custom ROMs, emulators and debug builds) never decide the result
  on their own.
- A check that can't run returns `CheckStatus.failed`; nothing throws. A check
  that doesn't exist on the platform returns `CheckStatus.notApplicable`,
  including jailbreak detection on the iOS Simulator.

### Screen
- `DeviceShield.screenshots` (Android 14+ and iOS) and
  `DeviceShield.screenRecordingChanges` / `isScreenRecorded()` (iOS).
- `setScreenshotProtection` and `setAppSwitcherProtection`. On Android both
  use `FLAG_SECURE`, tracked separately and re-applied after configuration
  changes. iOS screenshot protection is experimental until verified on a
  device.

### Platform
- Android checks run on a background thread.
- Android 14+: declares `DETECT_SCREEN_CAPTURE`, required for screenshot
  detection.
- Minimum Android API 21, iOS 15.0.
