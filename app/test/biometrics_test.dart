import 'package:device_shield/device_shield.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _methods = MethodChannel('device_shield/native_bridge');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Future<Object?>? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(_methods, handler);
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(_methods, null);
    DeviceShield.callTimeout = const Duration(seconds: 5);
  });

  Future<BiometricResult> authenticate() =>
      DeviceShield.authenticateWithBiometrics(
        title: 'Sign in',
        reason: 'To pay',
      );

  group('DeviceShield.biometricAvailability', () {
    test('should return the native status when it is known', () async {
      answer((_) async => {'status': 'notEnrolled'});

      expect(
        await DeviceShield.biometricAvailability(),
        BiometricAvailability.notEnrolled,
      );
    });

    test('should return error when the status is unknown', () async {
      answer((_) async => {'status': 'somethingNew'});

      expect(
        await DeviceShield.biometricAvailability(),
        BiometricAvailability.error,
      );
    });

    test('should return unsupported when the platform has no plugin', () async {
      answer((_) async => throw MissingPluginException());

      expect(
        await DeviceShield.biometricAvailability(),
        BiometricAvailability.unsupported,
      );
    });
  });

  group('DeviceShield.authenticateWithBiometrics', () {
    test('should pass the prompt text to the platform', () async {
      Object? arguments;
      answer((call) async {
        arguments = call.arguments;
        return {'status': 'success'};
      });

      final result = await DeviceShield.authenticateWithBiometrics(
        title: 'Sign in',
        reason: 'To pay',
        cancelLabel: 'Not now',
      );

      expect(result, BiometricResult.success);
      expect(arguments, {
        'title': 'Sign in',
        'reason': 'To pay',
        'cancelLabel': 'Not now',
      });
    });

    test('should wait for the user beyond the call timeout', () async {
      DeviceShield.callTimeout = const Duration(milliseconds: 10);
      answer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return {'status': 'canceled'};
      });

      expect(await authenticate(), BiometricResult.canceled);
    });

    test('should return error when the platform throws', () async {
      answer((_) async => throw PlatformException(code: 'boom'));

      expect(await authenticate(), BiometricResult.error);
    });

    test('should return error when the response is malformed', () async {
      answer((_) async => 'success');

      expect(await authenticate(), BiometricResult.error);
    });

    test('should return unsupported when the platform has no plugin', () async {
      answer((_) async => throw MissingPluginException());

      expect(await authenticate(), BiometricResult.unsupported);
    });

    test('should reject empty prompt text before calling the platform', () {
      var called = false;
      answer((_) async {
        called = true;
        return {'status': 'success'};
      });

      expect(
        () => DeviceShield.authenticateWithBiometrics(title: ' ', reason: 'x'),
        throwsArgumentError,
      );
      expect(
        () => DeviceShield.authenticateWithBiometrics(title: 'x', reason: ''),
        throwsArgumentError,
      );
      expect(called, isFalse);
    });
  });
}
