// Runs the real native checks on a device or emulator:
//   cd app/example && flutter test integration_test
import 'dart:io';

import 'package:device_shield/device_shield.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every check runs on this platform', (tester) async {
    final report = await DeviceShield.check();

    for (final result in report.all) {
      // Printed so a device run records what actually fired.
      // ignore: avoid_print
      print(result);
      expect(result.status, isNot(CheckStatus.failed), reason: '$result');
    }
    if (Platform.isAndroid) {
      expect(report.jailbreak.status, CheckStatus.notApplicable);
      expect(report.root.status, isNot(CheckStatus.notApplicable));
    }
    if (Platform.isIOS) {
      expect(report.root.status, CheckStatus.notApplicable);
      // The Simulator can't be jailbroken, so the check doesn't apply there.
      final onSimulator = report.emulator.detected;
      expect(
        report.jailbreak.status,
        onSimulator
            ? CheckStatus.notApplicable
            : isNot(CheckStatus.notApplicable),
      );
    }
  });

  testWidgets('the developer options check runs on this platform', (
    tester,
  ) async {
    final result = await DeviceShield.checkDeveloperOptions();

    // ignore: avoid_print
    print(result);
    expect(
      result.status,
      Platform.isIOS
          ? CheckStatus.notApplicable
          : isNot(anyOf(CheckStatus.failed, CheckStatus.notApplicable)),
    );
  });

  testWidgets('copySensitive removes its own text after the delay', (
    tester,
  ) async {
    const delay = Duration(seconds: 2);
    expect(await DeviceShield.copySensitive('123456', clearAfter: delay), true);
    expect((await Clipboard.getData(Clipboard.kTextPlain))?.text, '123456');

    await Future<void>.delayed(delay + const Duration(seconds: 1));

    expect((await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '', '');
  });

  testWidgets('copySensitive leaves text the user copied since', (
    tester,
  ) async {
    const delay = Duration(seconds: 2);
    await DeviceShield.copySensitive('123456', clearAfter: delay);
    await Clipboard.setData(const ClipboardData(text: 'mine'));

    await Future<void>.delayed(delay + const Duration(seconds: 1));

    expect((await Clipboard.getData(Clipboard.kTextPlain))?.text, 'mine');
  });

  testWidgets('secure storage round-trips values', (tester) async {
    const storage = DeviceShield.secureStorage;
    await storage.deleteAll();

    expect(await storage.read('token'), isNull);
    await storage.write('token', 'first ✓');
    await storage.write('other', 'second');
    expect(await storage.read('token'), 'first ✓');

    await storage.write('token', 'replaced');
    expect(await storage.read('token'), 'replaced');

    await storage.delete('token');
    expect(await storage.read('token'), isNull);
    expect(await storage.read('other'), 'second');

    await storage.deleteAll();
    expect(await storage.read('other'), isNull);
  });

  // Availability only: an authenticate call would wait for a person.
  testWidgets('biometric availability can be read', (tester) async {
    final availability = await DeviceShield.biometricAvailability();

    // ignore: avoid_print
    print('biometricAvailability: ${availability.name}');
    expect(
      availability,
      isNot(
        anyOf(BiometricAvailability.error, BiometricAvailability.unsupported),
      ),
    );
  });

  testWidgets('integrity calls answer without throwing', (tester) async {
    final IntegrityResult result;
    if (Platform.isIOS) {
      final supported = await DeviceShield.appAttest.isSupported();
      result = await DeviceShield.appAttest.generateKey();
      // ignore: avoid_print
      print('appAttest supported: $supported, generateKey: $result');
      if (!supported) {
        expect((result as IntegrityFailure).error, IntegrityError.unsupported);
      }
    } else {
      expect(await DeviceShield.appAttest.isSupported(), isFalse);
      final attest = await DeviceShield.appAttest.generateKey();
      expect((attest as IntegrityFailure).error, IntegrityError.unsupported);

      // A made-up project number: this checks the call path, not a verdict.
      result = await DeviceShield.requestPlayIntegrityToken(
        requestHash: 'integration-test',
        cloudProjectNumber: 1,
      );
      // ignore: avoid_print
      print('requestPlayIntegrityToken: $result');
    }
    expect(result, isNotNull);
  });

  testWidgets('events report checks and protection changes', (tester) async {
    final events = <SecurityEvent>[];
    final subscription = DeviceShield.events.listen(events.add);

    await DeviceShield.checkDebugger();
    await DeviceShield.setAppSwitcherProtection(false);
    await tester.pump();
    await subscription.cancel();

    // ignore: avoid_print
    print('events: $events');
    expect(
      events.whereType<CheckCompleted>().single.result.type,
      CheckType.debugger,
    );
    expect(
      events.whereType<ProtectionChanged>().single.protection,
      Protection.appSwitcher,
    );
  });

  testWidgets('screen protection can be turned on and off', (tester) async {
    final on = await DeviceShield.setAppSwitcherProtection(true);
    final off = await DeviceShield.setAppSwitcherProtection(false);

    expect(on, ProtectionResult.applied);
    expect(off, ProtectionResult.applied);
  });
}
