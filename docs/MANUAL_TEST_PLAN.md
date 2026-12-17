# Manual test plan (0.2.0)

How `device_shield` is verified on real platforms, and what has been
verified so far. Record negative results as carefully as positive ones.

The previous plan, written for the pre-0.1 API, is kept in
[`reports/MANUAL_TEST_PLAN_pre-0.1.md`](reports/MANUAL_TEST_PLAN_pre-0.1.md).

## 1. Automated device test

Runs every native check on a connected device, emulator or simulator:

```bash
cd app/example
flutter test integration_test -d <device-id>
```

On iOS, run it from a copy of `app/` named `device_shield` (F10 in
`HANDOVER.md`).

| Run | Date | Result | Signals observed |
|---|---|---|---|
| Android 17 emulator, API 37 (`sdk_gphone16k_arm64`) | 2026-09-28 | 2/2 pass | root: none · emulator: `hardware`, `product` (detected) · debugger: `debuggable_flag` (clear) · mock location: none |
| iOS 26.5 Simulator, iPhone 17 Pro | 2026-09-28 | 2/2 pass | root: not applicable · jailbreak: not applicable · emulator: `simulator_target` (detected) · debugger: none · mock location: none |
| Physical Android device | — | Not run | |
| Physical iPhone | — | Not run | |

## 2. Manual checks with the example app

Build and run `app/example`. Use a release build on Android
(`flutter build apk --release`), since a debug APK started outside
`flutter run` can stall on the splash screen.

| # | Check | Android 17 emulator | iOS 26.5 Simulator | Physical iPhone |
|---|---|---|---|---|
| M1 | App starts; all five checks show a status, none `Failed` | ✓ | ✓ | |
| M2 | Screenshot: the event log shows "Screenshot taken" | ✓ (`adb shell input keyevent 120`) | Not tested | |
| M3 | Screenshot protection on: system screenshot content is black | ✓ | Can't be verified on the Simulator | **See §3** |
| M4 | Screenshot protection on: screen recording content is black | Not tested | Can't be verified on the Simulator | **See §3** |
| M5 | Screenshot protection on, then rotate: still black | ✓ | — | |
| M6 | Screenshot protection off: captures show content again | ✓ | ✓ layout and touch unaffected | |
| M7 | Screenshot protection on and off: layout, scrolling and taps unaffected | ✓ | ✓ | |
| M8 | App-switcher protection on: the app-switcher snapshot hides content | Not tested | Earlier Simulator run ✓ | |
| M9 | Screen recording starts/stops: "Screen being recorded" updates | — | Not tested | |

On Android, `dumpsys gfxinfo` can't measure Flutter frame timing, because
Flutter renders to its own surface. That checks run off the main thread is
covered by JVM tests instead (`DeviceShieldPluginTest`).

## 3. iOS screenshot protection on a physical iPhone

iOS screenshot protection relies on undocumented UIKit behaviour, and the
Simulator can't show whether it blocks captures. This decides whether 0.1.0
ships it (as experimental) or reports `unsupported`.

1. Build the example from a copy named `device_shield` and run it on the
   iPhone (release or profile mode):
   ```bash
   cd <copy>/device_shield/example && flutter run --release -d <iphone-id>
   ```
2. Turn on **Screenshot protection**. The switch turns on only if the
   platform reported `applied`; the event log shows the result.
3. Take a screenshot (side button + volume up). Open it in Photos.
   **Pass:** the app's content is black or blank.
4. Start a screen recording from Control Center, return to the app for a
   few seconds, and stop. **Pass:** the app's content is black or blank in
   the recording.
5. With protection still on, scroll, tap both switches, rotate to landscape
   and back, and open and close the app switcher. **Pass:** layout and
   touch behave normally, and nothing is stuck.
6. Turn protection off and take another screenshot. **Pass:** content is
   visible again.

Record the iOS version, device model and each step's result here:

| Step | Result | Notes |
|---|---|---|
| iOS version / model | | |
| 3. Screenshot blank | | |
| 4. Recording blank | | |
| 5. Layout and touch normal | | |
| 6. Off restores content | | |

## 4. Developer options (Android)

Observed on the Android 17 emulator (API 37), 2026-12-10, through the
integration test with settings changed over `adb shell settings put global`:

| Settings | Result |
|---|---|
| Stock emulator: `development_settings_enabled` unset, `adb_enabled=1` | `detected`, `usb_debugging_enabled` |
| `development_settings_enabled=1` | `detected`, `developer_options_enabled` and `usb_debugging_enabled` |
| `development_settings_enabled=0` | `detected`, `usb_debugging_enabled` |

Not yet observed: a `clear` result and `wireless_debugging_enabled`. Both
need a physical phone, because the test reaches the emulator over adb. On a
phone:

1. With developer options off, run the example app from a release APK
   installed over USB, then unplug and turn USB debugging off. **Pass:** the
   developer options row is `clear`.
2. Turn on developer options and wireless debugging. **Pass:** the row lists
   `developer_options_enabled` and `wireless_debugging_enabled`.

## 5. Overlay protection (Android)

Observed on the Android 17 emulator (API 37), 2026-12-10, with a test app
that draws a full-screen, non-touchable `TYPE_APPLICATION_OVERLAY` window
(`SYSTEM_ALERT_WINDOW` granted with `adb shell appops`), and the example app
from a release APK:

| Scenario | Result |
|---|---|
| Overlay at 50% opacity, protection off, tap | ✓ `obscuredTouches` fired for each tap and swipe |
| Protection on | ✓ `applied`; the overlay was force-hidden (`dumpsys window`: `isOnScreen=false`); a tap fired nothing |
| Protection off again | ✓ overlay back on screen; a tap fired `obscuredTouches` again |
| Overlay fully opaque, protection off, tap | No event: Android 12+ blocks the tap before the app sees it |

Not yet observed: `filterTouchesWhenObscured` dropping taps on its own, which
needs Android 11 or older (below API 31 the overlay isn't hidden). Run the
same scenarios on an API 30 emulator: with protection on, the overlay stays
visible, `obscuredTouches` still fires, and the tapped button doesn't respond.

## 6. Screen recording detection (Android 15+)

Observed on the Android 17 emulator (API 37), 2026-12-10, with the example
app from a release APK:

| Scenario | Result |
|---|---|
| No recording | ✓ `isScreenRecorded()` returned `false` |
| System screen recorder started (Quick Settings tile, "Single app": the example app) | ✓ `screenRecordingChanges` emitted `true`; the row showed "Yes" |

Repeated after an emulator reboot (no projection listed in
`dumpsys media_projection`) with the combined 0.2.0 build: the row went from
"No" to "Yes", and `DeviceShield.events` delivered the change (the event log
showed "Screen recording started").

Both times the emulator's recorder then failed to encode (`IOException:
prepare failed`) and left its `MediaProjection` session running with no Stop
control, so the `false` transition wasn't observed. It needs a phone. On a phone: start the system
screen recorder, then stop it. **Pass:** `screenRecordingChanges` emits
`true`, then `false`.

## 7. Runtime hook detection

Observed 2026-12-10:

| Scenario | Where | Result |
|---|---|---|
| Clean debug build | Android 17 emulator (API 37) | ✓ `clear` |
| Clean release build | Android 17 emulator (API 37) | ✓ `clear` |
| Frida gadget 17.31.1 (arm64) loaded at start-up, listen mode | Android 17 emulator (API 37), debug build | ✓ `detected`: `frida_in_memory`, `frida_threads` (the `frida-gadget` thread), `glib_threads` |
| Clean debug build | iOS 26.5 Simulator | ✓ `clear` |
| A dummy library named `FridaGadget.dylib` inserted with `DYLD_INSERT_LIBRARIES` | iOS 26.5 Simulator | ✓ `detected`: `frida_in_memory`, `dyld_env_var` |

To repeat the Android gadget run: put `libfrida-gadget.so` (from Frida's
GitHub releases) in `example/android/app/src/debug/jniLibs/arm64-v8a/`, with
a `libfrida-gadget.config.so` next to it containing
`{"interaction":{"type":"listen","on_load":"resume"}}`, set
`packaging.jniLibs.useLegacyPackaging = true`, and call
`System.loadLibrary("frida-gadget")` in `MainActivity`. Never commit the
gadget.

Not yet observed:
- `frida-server` attaching to a running app (needs a rootable emulator image).
  A script must be loaded for `gum-js-loop` to appear.
- Xposed / LSPosed and Substrate on real hooked devices. The logic is covered
  by unit tests only.
- The real Frida gadget on iOS. Frida's iOS gadget is built for devices, not
  the Simulator, so this needs a physical iPhone.

## 8. Clipboard protection

Observed 2026-12-10 with the integration test (2-second delay) and the example
app:

| Scenario | Android 17 emulator (API 37) | iOS 26.5 Simulator |
|---|---|---|
| Text is on the clipboard, then removed after the delay | ✓ | ✓ |
| Text the user copied afterwards is left alone | ✓ | ✓ |
| App in the background when the delay ends | ✓ removed once the app was back in front (not while in the background) | Not tested |
| Preview hidden in the system's copy confirmation | ✓ shown as dots | — |

Not yet observed: Universal Clipboard staying off a paired Mac (needs a
physical iPhone signed in to the same Apple Account), and the iOS expiry while
the app is suspended.

## 9. Secure storage

Observed 2026-12-10 with the integration test (write, replace, delete,
deleteAll, a non-ASCII value): ✓ Android 17 emulator (API 37), ✓ iOS 26.5
Simulator.

Not yet observed: the `unreadable` path after the Keystore key is lost,
Android 6–8 devices, the iOS `locked` state (needs a passcode-locked device
after restart), and whether values survive an app update.

## 10. Biometric authentication

Observed 2026-12-10 with the example app's "Authenticate with biometrics"
button and the device test.

| Case | Android 17 emulator (API 37) | iOS 26.5 Simulator |
|---|---|---|
| Nothing enrolled | `notEnrolled` | `notEnrolled` |
| Enrolled | `available` | `available` |
| Matching finger or face | `success` | `success` |
| Cancel button | `canceled` | `canceled`, after a non-matching face; no "Enter Password" button |
| App sent to the background during the prompt | `canceled` | Not tested |
| Too many non-matching fingers | Android 17 offers PIN recovery in the prompt; backing out returned `canceled`. `lockedOut` was not observed | Not tested |
| No `NSFaceIDUsageDescription` | — | `missingUsageDescription` from both calls; no prompt shown |

Emulator setup: `adb shell locksettings set-pin 1234`, enrol in Settings with
`adb emu finger touch 1`, and clear it afterwards with
`adb shell locksettings clear --old 1234`. Simulator: enrol with
`notifyutil -s com.apple.BiometricKit.enrollmentChanged 1`, then match with
`notifyutil -p com.apple.BiometricKit_Sim.pearl.match` (both through
`xcrun simctl spawn <device>`).

Still needed on hardware:

1. **iPhone with Face ID, usage description removed.** Whether iOS would
   really terminate the app is what the guard prevents, and the Simulator
   can't show it. **Pass:** `missingUsageDescription`, app keeps running.
2. **Android 9 phone.** **Pass:** availability reads `available` with a
   fingerprint enrolled, and the prompt returns `success`.
3. **Lockout on a phone.** **Pass:** `lockedOut` after the attempt limit.

## 11. App integrity

Observed 2026-12-10 through the device test:

| Case | Result |
|---|---|
| Android 17 emulator (Google Play image), made-up cloud project number | `IntegrityFailure(invalidRequest, -16)`: Play was reached and rejected the project |
| Android 17 emulator, App Attest calls | `isSupported()` is `false`; `generateKey()` returns `unsupported` |
| iOS 26.5 Simulator | `isSupported()` is `false`; `generateKey()` returns `unsupported` |

`AppAttestTests.swift` and `BiometricAuthTests.swift` (error-code mapping)
passed on the iOS 26.5 Simulator, run by appending them to the example's
`RunnerTests.swift` in a copy named `device_shield` (`swift test` can't
resolve UIKit and Flutter).

Not yet observed. 0.2.0 shipped without these (owner's decision, 2026-12-17);
they're still needed:

1. **A real Play Integrity token.** Link a Cloud project in the Play Console,
   install the example through internal app sharing, and run it with
   `--dart-define=CLOUD_PROJECT_NUMBER=<number>`. **Pass:** the event log
   shows `IntegritySuccess`, and Google's `decodeIntegrityToken` accepts the
   token with the same request hash.
2. **App Attest on an iPhone** with the App Attest capability. **Pass:**
   `generateKey`, `attestKey` and `generateAssertion` return values, and a
   server verifies the attestation.

## 12. Security events

Observed 2026-12-10 through the device test on the Android 17 emulator and
the iOS 26.5 Simulator: `checkDebugger()` and `setAppSwitcherProtection`
each produced one event of the matching type. Screenshot and obscured-tap
events reuse the native events verified in section 2 (M2) and section 5;
the Dart tests cover their mapping to `SecurityEvent` types.

To check by hand: run the example app with a hook or Frida gadget present
(section 7). **Pass:** the event log shows `Detected hooking:` with the
signal ids.
