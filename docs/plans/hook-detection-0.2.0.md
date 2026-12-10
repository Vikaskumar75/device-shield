# Runtime hook detection plan (0.2.0)

**Status:** proposed, 2026-09-29 · **Target release:** 0.2.0

## Goal

Detect instrumentation frameworks that hook into the app at runtime: Frida
(server or gadget), Xposed / LSPosed / EdXposed, and Cydia Substrate or its
successors (libhooker, Substitute, ElleKit).

It matters because these tools are how an attacker defeats every check
0.1.0 already has: they hook `checkRoot()` and make it return `clear`.
Detecting the hooking framework raises the cost of that attack.

**Not a goal:** stopping a determined attacker. Frida can be rebuilt with its
strings renamed, its port changed, and its threads hidden, and the check
itself can be hooked. This is an arms race, and the docs must say so plainly.

## API

One new check, following the existing shape:

```dart
final result = await DeviceShield.checkHooking(); // CheckResult
report.hooking;                                   // in DeviceShield.check()
```

- A new `CheckType.hooking` value. **This is a breaking change for
  exhaustive `switch` statements over `CheckType`.** Acceptable in a 0.x minor
  release; the CHANGELOG must call it out.
- `SecurityReport` gains `hooking`; `all`, `detections`, `anyDetected` and
  `anyFailed` include it.
- The check runs on every platform the plugin supports, so it's never
  `notApplicable`.
- No background monitoring. Frida can attach after start-up, so the docs tell
  apps to run the check at sensitive moments (login, payment) rather than
  once.

## Signals

Every signal gets an explicit strength in `signal_strengths.dart`, and the
existing test fails if one is missing.

### Android

| Signal | How it's detected | Proposed strength |
|---|---|---|
| `frida_in_memory` | `/proc/self/maps` contains `frida-agent`, `frida-gadget`, `libfrida` or `gum-js` | Strong |
| `frida_threads` | A thread in `/proc/self/task/*/comm` is named `gum-js-loop`, `gmain`, `gdbus` or `pool-frida` | Strong for `gum-js-loop` and `pool-frida`; `gmain`/`gdbus` medium (GLib names, rare but possible elsewhere) |
| `frida_port_open` | A TCP connect to `127.0.0.1:27042` (Frida's default) succeeds, with a short timeout | Medium (see open question 1) |
| `xposed_in_process` | `de.robv.android.xposed.XposedBridge` can be loaded, or a fresh exception's stack trace contains `de.robv.android.xposed`, `org.lsposed` or `LSPHooker` | Strong |
| `hook_library_in_memory` | `/proc/self/maps` contains `XposedBridge.jar`, `liblspd`, `libsubstrate` or `libriru` | Strong |
| `hooking_apps_installed` | One of the Xposed, LSPosed, EdXposed or VirtualXposed manager apps is installed. Needs new `<queries>` entries | Medium (installed isn't the same as active in this app) |

### iOS

| Signal | How it's detected | Proposed strength |
|---|---|---|
| `frida_in_memory` | A loaded image (`_dyld_image_count` / `_dyld_get_image_name`) contains `FridaGadget`, `frida-agent` or `libfrida` | Strong |
| `hook_library_in_memory` | A loaded image contains `MobileSubstrate`, `libsubstrate`, `SubstrateLoader`, `libhooker`, `substitute`, `ellekit` or `libcycript` | Strong |
| `frida_port_open` | Same as Android, on loopback | Medium |
| `dyld_env_var` | `DYLD_INSERT_LIBRARIES` is set; reuses the jailbreak check's signal id and strength | Strong |

The image scan is the full `_dyld` iteration that `JailbreakDetector.swift`
deliberately left out. This module is where it belongs.

## Implementation

Native code follows the existing pattern: `check()` reads the platform, and
a pure `evaluate(...)` decides.

- **Android:** `HookDetector.kt`, dispatched through `respondInBackground`,
  so it runs off the main thread.
  - The `/proc` reads are bounded: stop at the first match, and cap the lines
    read.
  - The socket probe uses a roughly 100 ms connect timeout.
- **iOS:** `HookDetector.swift`.
  - The image scan takes well under a millisecond.
  - The port probe is a non-blocking connect with a short timeout.
  - Both still run on the main thread (F2 on iOS). Acceptable at these costs;
    measure it.
- **Dart:** `checkHooking()`, the report field, the strength entries, and
  tests in the style of the existing ones.
- **Example app:** add a "Hooking" row. It falls out of `report.all`.

## Verification

Hook detection is only worth shipping if we've watched it catch Frida.

| Scenario | How | Where |
|---|---|---|
| Clean device reports `clear` | Integration test | Android emulator, iOS Simulator |
| Frida gadget injected | Embed `frida-gadget` in a **debug-only** build of the example; it loads at start-up and listens on 27042. No root needed | Android emulator; iOS Simulator (gadget dylib) |
| `frida-server` attach | Needs a rootable emulator image (Google APIs, not Play) or a rooted phone | Emulator image to be downloaded |
| Xposed / LSPosed | Needs a rooted device with LSPosed | **Not verifiable here.** Unit tests only; the docs say so |
| Detection logic | Pure `evaluate()` unit tests on every signal: Kotlin and Swift, plus Dart classification | CI |

Frida binaries are downloaded from the official `frida/frida` GitHub releases,
only with the owner's approval. They never go into the published package:
debug build variant only, and excluded by `.pubignore`.

## Documentation

- A new page, *Detection → Runtime hooks*: signals, the evasion limits, and
  "run it at sensitive moments".
- The signals page, API reference, platform support and verification tables,
  the landing page (moved from *Coming soon* to features), the roadmap, the
  README (both copies) and the CHANGELOG `0.2.0` entry, including the
  breaking `CheckType` change.
- The security model page: hook detection raises the cost of attacks; it's
  not attestation.

## Acceptance criteria

1. With the Frida gadget injected, `checkHooking()` returns `detected` on the
   Android emulator and the iOS Simulator. Recorded in `MANUAL_TEST_PLAN.md`.
2. A clean emulator, Simulator and release build return `clear`.
3. The check never throws, and on failure returns `failed`.
4. On Android it runs off the main thread (JVM test).
5. `app/tool/check.sh` passes, pana scores 160/160, and the docs site builds
   with no broken links.

## Risks

- **Evasion:** renamed Frida builds and hidden LSPosed defeat string-based
  checks. We document this; we don't chase every variant.
- **False positives:** apps that bundle their own GLib could trigger
  `gmain`/`gdbus`, which is why those are medium, not strong.
- **Android permission:** the loopback probe needs the host app's `INTERNET`
  permission. The plugin must not add it (it's an extra permission, and the
  docs promise no network use). Without it, `frida_port_open` simply never
  fires.
- **Privacy wording:** a loopback connect sends nothing off the device, but
  "no network requests" in the docs becomes "no requests leave the device".
- **Play and App Store review:** scanning `/proc` and loaded images is
  common and allowed. New `<queries>` entries are fine under Play's
  package-visibility policy, since they're specific packages, not
  `QUERY_ALL_PACKAGES`.

## Open questions for the owner

1. **Frida port strength:** medium (proposed; the port can be changed, and
   another app could use it) or strong (an open 27042 is very rarely
   anything else)?
2. **`hooking_apps_installed`:** include it as a medium signal, which needs
   about 5 more `<queries>` entries merged into host apps, or leave it out?
3. **Downloading Frida for verification:** approve fetching `frida-gadget`
   (and optionally a rootable emulator image, about 1.5 GB) for testing?

## Before or alongside this

- The iPhone test of iOS screenshot protection (`MANUAL_TEST_PLAN.md` §3)
  is still open from 0.1.0.
- The gap fills (Android 15 recording, iOS `isSimulatedBySoftware`, iOS F2)
  can ship in 0.2.0 too, if wanted. They're small and independent of this
  module.
