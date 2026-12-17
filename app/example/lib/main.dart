import 'dart:async';
import 'dart:io';

import 'package:device_shield/device_shield.dart';
import 'package:flutter/material.dart';

void main() => runApp(const ExampleApp());

/// A one-screen demo of every device_shield feature.
class ExampleApp extends StatelessWidget {
  /// Creates the demo app.
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'device_shield example',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

/// Runs the checks and toggles the protections.
class HomePage extends StatefulWidget {
  /// Creates the home page.
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  SecurityReport? _report;
  CheckResult? _developerOptions;
  bool _checking = false;

  bool _screenshotProtection = false;
  bool _appSwitcherProtection = false;
  bool _overlayProtection = false;
  bool? _screenRecorded;
  final List<String> _events = [];
  final List<StreamSubscription<Object?>> _subscriptions = [];

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(DeviceShield.events.listen(_logSecurityEvent))
      ..add(
        DeviceShield.screenRecordingChanges.listen((recording) {
          setState(() => _screenRecorded = recording);
          _log(
            recording ? 'Screen recording started' : 'Screen recording stopped',
          );
        }),
      );
    unawaited(_refreshRecording());
    unawaited(_runChecks());
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  Future<void> _runChecks() async {
    setState(() => _checking = true);
    final (report, developerOptions) = await (
      DeviceShield.check(),
      DeviceShield.checkDeveloperOptions(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _report = report;
      _developerOptions = developerOptions;
      _checking = false;
    });
  }

  Future<void> _refreshRecording() async {
    final recorded = await DeviceShield.isScreenRecorded();
    if (mounted) setState(() => _screenRecorded = recorded);
  }

  Future<void> _setProtection({
    required bool screenshot,
    required bool enabled,
  }) async {
    final result = screenshot
        ? await DeviceShield.setScreenshotProtection(enabled)
        : await DeviceShield.setAppSwitcherProtection(enabled);
    if (!mounted) return;
    if (result == ProtectionResult.applied) {
      setState(() {
        if (screenshot) {
          _screenshotProtection = enabled;
        } else {
          _appSwitcherProtection = enabled;
        }
      });
    }
    _log(
      '${screenshot ? 'Screenshot' : 'App-switcher'} protection '
      '${enabled ? 'on' : 'off'}: ${result.name}',
    );
  }

  Future<void> _setOverlayProtection(bool enabled) async {
    final result = await DeviceShield.setOverlayProtection(enabled);
    if (!mounted) return;
    if (result == ProtectionResult.applied) {
      setState(() => _overlayProtection = enabled);
    }
    _log('Overlay protection ${enabled ? 'on' : 'off'}: ${result.name}');
  }

  Future<void> _copyAccountNumber() async {
    final copied = await DeviceShield.copySensitive(
      '4821 0000 1234',
      clearAfter: const Duration(seconds: 15),
    );
    _log(
      copied
          ? 'Account number copied; cleared in 15 s'
          : 'Account number not copied',
    );
  }

  Future<void> _authenticate() async {
    final availability = await DeviceShield.biometricAvailability();
    final result = await DeviceShield.authenticateWithBiometrics(
      title: 'Confirm it\'s you',
      reason: 'Authenticate to view your balance',
    );
    _log('Biometrics (${availability.name}): ${result.name}');
  }

  // Pass your own with --dart-define=CLOUD_PROJECT_NUMBER=<number>.
  static const _cloudProjectNumber = int.fromEnvironment(
    'CLOUD_PROJECT_NUMBER',
    defaultValue: 1,
  );

  Future<void> _requestIntegrity() async {
    // A real app hashes the request it is about to send to its server.
    const requestHash = 'example-request-hash';
    final result = Platform.isIOS
        ? await DeviceShield.appAttest.generateKey()
        : await DeviceShield.requestPlayIntegrityToken(
            requestHash: requestHash,
            cloudProjectNumber: _cloudProjectNumber,
          );
    _log('Integrity: $result');
  }

  // Protection, biometric and recording events are logged where they're
  // triggered, so only the rest are logged here.
  void _logSecurityEvent(SecurityEvent event) {
    final message = switch (event) {
      ScreenshotTaken() => 'Screenshot taken',
      ObscuredTouchDetected() => 'Tap through another app\'s window',
      CheckCompleted(:final result) when result.detected =>
        'Detected ${result.type.name}: '
            '${result.signals.map((signal) => signal.id).join(', ')}',
      CheckCompleted() ||
      ScreenRecordingChanged() ||
      ProtectionChanged() ||
      BiometricAuthenticationCompleted() => null,
    };
    if (message != null) _log(message);
  }

  void _log(String message) {
    if (!mounted) return;
    final time = TimeOfDay.now().format(context);
    setState(() => _events.insert(0, '$time  $message'));
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Scaffold(
      appBar: AppBar(title: const Text('device_shield')),
      body: RefreshIndicator(
        onRefresh: _runChecks,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _SectionHeader(
              title: 'Device checks',
              trailing: _checking
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      tooltip: 'Run checks again',
                      icon: const Icon(Icons.refresh),
                      onPressed: _runChecks,
                    ),
            ),
            if (report == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final result in [...report.all, ?_developerOptions])
                _CheckTile(result),
            const SizedBox(height: 24),
            const _SectionHeader(title: 'Screen'),
            SwitchListTile(
              title: const Text('Screenshot protection'),
              subtitle: const Text('Blocks screenshots and recording'),
              value: _screenshotProtection,
              onChanged: (value) =>
                  _setProtection(screenshot: true, enabled: value),
            ),
            SwitchListTile(
              title: const Text('App-switcher protection'),
              subtitle: const Text('Hides content in the app switcher'),
              value: _appSwitcherProtection,
              onChanged: (value) =>
                  _setProtection(screenshot: false, enabled: value),
            ),
            SwitchListTile(
              title: const Text('Overlay protection'),
              subtitle: const Text('Blocks taps through other apps\' windows'),
              value: _overlayProtection,
              onChanged: _setOverlayProtection,
            ),
            ListTile(
              title: const Text('Screen being recorded'),
              trailing: Text(switch (_screenRecorded) {
                true => 'Yes',
                false => 'No',
                null => 'Unknown on this platform',
              }),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance),
                title: const Text('Sample sensitive content'),
                subtitle: const Text('Account •••• 4821 · Balance 12,450.00'),
                trailing: IconButton(
                  tooltip: 'Copy account number',
                  icon: const Icon(Icons.copy),
                  onPressed: _copyAccountNumber,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionHeader(title: 'Authentication'),
            ListTile(
              leading: const Icon(Icons.fingerprint),
              title: const Text('Authenticate with biometrics'),
              onTap: _authenticate,
            ),
            const SizedBox(height: 24),
            const _SectionHeader(title: 'App integrity'),
            ListTile(
              leading: const Icon(Icons.verified_user),
              title: Text(
                Platform.isIOS
                    ? 'Generate an App Attest key'
                    : 'Request a Play Integrity token',
              ),
              subtitle: const Text('Your server must verify the result'),
              onTap: _requestIntegrity,
            ),
            const SizedBox(height: 24),
            const _SectionHeader(title: 'Events'),
            if (_events.isEmpty)
              const ListTile(
                title: Text('Take a screenshot or start a screen recording.'),
              )
            else
              for (final event in _events.take(20))
                ListTile(dense: true, title: Text(event)),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile(this.result);

  final CheckResult result;

  static const _titles = {
    CheckType.root: 'Root',
    CheckType.jailbreak: 'Jailbreak',
    CheckType.emulator: 'Emulator / simulator',
    CheckType.debugger: 'Debugger',
    CheckType.mockLocation: 'Mock location',
    CheckType.developerOptions: 'Developer options (not in check())',
    CheckType.hooking: 'Runtime hooks',
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (icon, color, label) = switch (result.status) {
      CheckStatus.detected => (Icons.warning_amber, colors.error, 'Detected'),
      CheckStatus.clear => (
        Icons.check_circle_outline,
        colors.primary,
        'Clear',
      ),
      CheckStatus.notApplicable => (
        Icons.remove_circle_outline,
        colors.outline,
        'Not applicable',
      ),
      CheckStatus.failed => (Icons.error_outline, colors.tertiary, 'Failed'),
    };
    final details = [
      ?result.error,
      if (result case MockLocationResult(locationPermissionGranted: false))
        'No location permission: location signals skipped',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(child: Text(_titles[result.type]!)),
                Text(label, style: TextStyle(color: color)),
              ],
            ),
            if (result.signals.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final signal in result.signals)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${signal.id} · ${signal.strength.name}'),
                    ),
                ],
              ),
            ],
            for (final detail in details)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  detail,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
