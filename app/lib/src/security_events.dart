import 'dart:async';

import 'biometrics.dart';
import 'results.dart';

/// A protection that [ProtectionChanged] reports on.
enum Protection {
  /// `setScreenshotProtection`.
  screenshot,

  /// `setAppSwitcherProtection`.
  appSwitcher,

  /// `setOverlayProtection`.
  overlay,
}

/// Something security-relevant that happened in this app, from
/// `DeviceShield.events`.
///
/// Events carry results and states, never secrets: no stored values, tokens,
/// clipboard text or locations. The SDK doesn't keep or send them; forward
/// them to your own logging or backend if you need a record.
sealed class SecurityEvent {
  /// Creates an event. Normally created by the SDK, not by apps.
  SecurityEvent({DateTime? time}) : time = time ?? DateTime.now();

  /// When the SDK observed it, in local time.
  final DateTime time;
}

/// A check finished: one of the `check…()` methods, or each check that
/// `check()` runs.
final class CheckCompleted extends SecurityEvent {
  /// Creates an event. Normally created by the SDK, not by apps.
  CheckCompleted(this.result, {super.time});

  /// The check's result, including its signals.
  final CheckResult result;

  @override
  String toString() => 'CheckCompleted($result)';
}

/// The user took a screenshot.
final class ScreenshotTaken extends SecurityEvent {
  /// Creates an event. Normally created by the SDK, not by apps.
  ScreenshotTaken({super.time});

  @override
  String toString() => 'ScreenshotTaken()';
}

/// Screen recording, mirroring or an external display started or stopped.
final class ScreenRecordingChanged extends SecurityEvent {
  /// Creates an event. Normally created by the SDK, not by apps.
  ScreenRecordingChanged({required this.isRecorded, super.time});

  /// Whether the screen is now being recorded.
  final bool isRecorded;

  @override
  String toString() => 'ScreenRecordingChanged(isRecorded: $isRecorded)';
}

/// A tap reached the app through another app's window (Android).
final class ObscuredTouchDetected extends SecurityEvent {
  /// Creates an event. Normally created by the SDK, not by apps.
  ObscuredTouchDetected({super.time});

  @override
  String toString() => 'ObscuredTouchDetected()';
}

/// The app turned a protection on or off.
final class ProtectionChanged extends SecurityEvent {
  /// Creates an event. Normally created by the SDK, not by apps.
  ProtectionChanged({
    required this.protection,
    required this.enabled,
    required this.result,
    super.time,
  });

  /// Which protection.
  final Protection protection;

  /// Whether the app asked to turn it on.
  final bool enabled;

  /// What the platform did.
  final ProtectionResult result;

  @override
  String toString() =>
      'ProtectionChanged(${protection.name}, '
      '${enabled ? 'on' : 'off'}: ${result.name})';
}

/// A biometric prompt finished.
final class BiometricAuthenticationCompleted extends SecurityEvent {
  /// Creates an event. Normally created by the SDK, not by apps.
  BiometricAuthenticationCompleted(this.result, {super.time});

  /// How it ended.
  final BiometricResult result;

  @override
  String toString() => 'BiometricAuthenticationCompleted(${result.name})';
}

/// Fans SDK-side events and native events out to `DeviceShield.events`.
/// Not exported.
final class SecurityEventHub {
  /// [nativeEvents] is listened to only while `events` has a listener.
  SecurityEventHub(this._nativeEvents);

  final Stream<SecurityEvent> Function() _nativeEvents;
  StreamSubscription<SecurityEvent>? _nativeSubscription;

  late final StreamController<SecurityEvent> _controller =
      StreamController.broadcast(onListen: _listenToNative, onCancel: _cancel);

  void _listenToNative() {
    _nativeSubscription = _nativeEvents().listen(
      _controller.add,
      onError: _controller.addError,
    );
  }

  // Clears the field before awaiting, so a listener that arrives during the
  // cancel starts a fresh subscription that isn't then wiped.
  Future<void> _cancel() async {
    final cancelling = _nativeSubscription?.cancel();
    _nativeSubscription = null;
    await cancelling;
  }

  /// Every event, to any number of listeners.
  Stream<SecurityEvent> get stream => _controller.stream;

  /// Emits [event] if anyone is listening; otherwise it's dropped, since the
  /// SDK keeps nothing.
  void add(SecurityEvent event) {
    if (_controller.hasListener) _controller.add(event);
  }
}
