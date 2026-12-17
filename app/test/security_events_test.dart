import 'package:device_shield/device_shield.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _methods = MethodChannel('device_shield/native_bridge');
const _events = EventChannel('device_shield/events');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Map<String, Object?> responses) {
    messenger.setMockMethodCallHandler(_methods, (call) async {
      if (!responses.containsKey(call.method)) {
        throw MissingPluginException();
      }
      return responses[call.method];
    });
  }

  void pushNativeEvents(List<Object?> events) {
    messenger.setMockStreamHandler(
      _events,
      MockStreamHandler.inline(
        onListen: (arguments, sink) => events.forEach(sink.success),
      ),
    );
  }

  setUp(() => pushNativeEvents([]));

  tearDown(() {
    messenger.setMockMethodCallHandler(_methods, null);
    messenger.setMockStreamHandler(_events, null);
  });

  group('DeviceShield.events', () {
    test('should report each check when check() runs', () async {
      answer({
        'checkRoot': {'signals': <String>[]},
        'checkJailbreak': {'applicable': false},
        'checkEmulator': {'signals': <String>[]},
        'checkDebugger': {'signals': <String>[]},
        'checkMockLocation': {'signals': <String>[]},
        'checkHooking': {
          'signals': ['frida_in_memory'],
        },
      });
      final events = <SecurityEvent>[];
      final subscription = DeviceShield.events.listen(events.add);

      await DeviceShield.check();
      await pumpEventQueue();
      await subscription.cancel();

      final types = events
          .whereType<CheckCompleted>()
          .map((event) => event.result.type)
          .toSet();
      expect(
        types,
        CheckType.values.toSet()..remove(CheckType.developerOptions),
      );
      final hooking = events.whereType<CheckCompleted>().singleWhere(
        (event) => event.result.type == CheckType.hooking,
      );
      expect(hooking.result.detected, isTrue);
    });

    test('should report a failed check when the platform fails', () async {
      answer({});
      final next = DeviceShield.events.first;

      await DeviceShield.checkDeveloperOptions();

      final event = await next as CheckCompleted;
      expect(event.result.status, CheckStatus.failed);
    });

    test('should report a protection change with its result', () async {
      answer({
        'setOverlayProtection': {'applied': true},
      });
      final next = DeviceShield.events.first;

      await DeviceShield.setOverlayProtection(true);

      final event = await next as ProtectionChanged;
      expect(event.protection, Protection.overlay);
      expect(event.enabled, isTrue);
      expect(event.result, ProtectionResult.applied);
    });

    test('should report how a biometric prompt ended', () async {
      answer({
        'authenticateWithBiometrics': {'status': 'canceled'},
      });
      final next = DeviceShield.events.first;

      await DeviceShield.authenticateWithBiometrics(title: 't', reason: 'r');

      final event = await next as BiometricAuthenticationCompleted;
      expect(event.result, BiometricResult.canceled);
    });

    test('should turn native events into typed events', () async {
      pushNativeEvents([
        {'callback': 'onScreenshotTaken', 'data': <String, Object?>{}},
        {'callback': 'somethingNew', 'data': <String, Object?>{}},
        'malformed',
        {
          'callback': 'onScreenCaptureStateChanged',
          'data': {'isCaptured': true},
        },
        {'callback': 'onObscuredTouch', 'data': <String, Object?>{}},
      ]);

      final events = await DeviceShield.events.take(3).toList();

      expect(events[0], isA<ScreenshotTaken>());
      expect((events[1] as ScreenRecordingChanged).isRecorded, isTrue);
      expect(events[2], isA<ObscuredTouchDetected>());
    });

    test('should reach every listener', () async {
      answer({
        'checkRoot': {'signals': <String>[]},
      });
      final first = DeviceShield.events.first;
      final second = DeviceShield.events.first;

      await DeviceShield.checkRoot();

      expect(await first, isA<CheckCompleted>());
      expect(await second, isA<CheckCompleted>());
    });

    test('should not hold events for later listeners', () async {
      answer({
        'checkRoot': {'signals': <String>[]},
        'checkEmulator': {'signals': <String>[]},
      });
      await DeviceShield.checkRoot();
      final next = DeviceShield.events.first;

      await DeviceShield.checkEmulator();

      final event = await next as CheckCompleted;
      expect(event.result.type, CheckType.emulator);
    });
  });
}
