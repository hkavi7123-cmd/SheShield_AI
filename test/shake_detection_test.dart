import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheshieldai/ai_guardian_service.dart';
import 'package:sheshieldai/background_guardian_service.dart';
import 'package:sheshieldai/connectivity_service.dart';
import 'package:sheshieldai/models/safety_evidence.dart';
import 'package:sheshieldai/services/dempster_shafer_service.dart';
import 'package:sheshieldai/services/safety_decision_engine.dart';
import 'package:sheshieldai/services/settings_service.dart';
import 'package:sheshieldai/shake_detector_service.dart';
import 'package:sheshieldai/smart_sos_service.dart';
import 'package:sheshieldai/sos_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel bgChannel =
      MethodChannel('com.sheshieldai/background_guardian');
  const MethodChannel smsChannel = MethodChannel('com.sheshieldai/sms');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SmartSosService.instance.reset();
    SafetyDecisionEngine.instance.clearAll();
    BackgroundGuardianService.instance.resetTestState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bgChannel, (MethodCall call) async {
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(smsChannel, (MethodCall call) async {
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bgChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(smsChannel, null);
    SmartSosService.instance.reset();
    SafetyDecisionEngine.instance.clearAll();
    BackgroundGuardianService.instance.resetTestState();
  });

  group('Shake Detection & Sensitivity Settings Tests', () {
    test('SettingsService calculates correct thresholds for low, medium, and high sensitivity', () async {
      final settings = SettingsService.instance;
      await settings.init();

      // Default should be medium (20 m/s²)
      expect(settings.shakeSensitivity, 'medium');
      expect(settings.shakeThreshold, 20.0);
      expect(settings.shakeCooldownMs, 3500);
      expect(settings.sosCountdown, 5);

      // High sensitivity
      await settings.setShakeSensitivity('high');
      expect(settings.shakeSensitivity, 'high');
      expect(settings.shakeThreshold, 15.0);

      // Low sensitivity
      await settings.setShakeSensitivity('low');
      expect(settings.shakeSensitivity, 'low');
      expect(settings.shakeThreshold, 27.0);

      // Reset to medium
      await settings.setShakeSensitivity('medium');

      // Resume protection on boot toggle
      expect(settings.resumeProtectionOnBoot, true);
      await settings.setResumeProtectionOnBoot(false);
      expect(settings.resumeProtectionOnBoot, false);
      await settings.setResumeProtectionOnBoot(true);
      expect(settings.resumeProtectionOnBoot, true);
    });

    test('False-positive rejection: single violent drop or adjacent samples do NOT trigger SOS', () {
      int shakeCount = 0;
      final detector = ShakeDetectorService(
        onShake: () => shakeCount++,
        shakeThreshold: 20.0,
        shakeCooldownMs: 3500,
        minSpikes: 2,
        spikeWindowMs: 1200,
        minSpikeIntervalMs: 140,
      );

      // Single violent impact (e.g. phone dropped on bed)
      detector.processNetAcceleration(35.0, timestampMs: 1000);
      expect(shakeCount, 0);

      // Adjacent sample from same impact (50ms later, no valley)
      detector.processNetAcceleration(28.0, timestampMs: 1050);
      expect(shakeCount, 0);

      // Normal walking acceleration
      detector.processNetAcceleration(4.0, timestampMs: 1200);
      expect(shakeCount, 0);
    });

    test('Intentional multi-spike shake triggers once and suppresses repeated shaking within cooldown', () {
      int shakeCount = 0;
      double? lastMagnitude;
      final detector = ShakeDetectorService(
        onShake: () => shakeCount++,
        onShakeDetected: (mag) => lastMagnitude = mag,
        shakeThreshold: 20.0,
        shakeCooldownMs: 3500,
        minSpikes: 2,
        spikeWindowMs: 1200,
        minSpikeIntervalMs: 140,
      );

      // Spike 1 -> Valley -> Spike 2 -> triggers
      detector.processNetAcceleration(24.0, timestampMs: 1000);
      detector.processNetAcceleration(3.0, timestampMs: 1080);
      detector.processNetAcceleration(26.5, timestampMs: 1200);
      expect(shakeCount, 1);
      expect(lastMagnitude, 26.5);

      // Repeated shaking within 3500ms cooldown is suppressed
      detector.processNetAcceleration(25.0, timestampMs: 2000);
      detector.processNetAcceleration(2.0, timestampMs: 2080);
      detector.processNetAcceleration(27.0, timestampMs: 2200);
      expect(shakeCount, 1);

      // After cooldown expires, new shake triggers again
      detector.processNetAcceleration(24.0, timestampMs: 5000);
      detector.processNetAcceleration(2.0, timestampMs: 5080);
      detector.processNetAcceleration(25.0, timestampMs: 5200);
      expect(shakeCount, 2);
    });

    test('Stopped detector clears spike state and stops cleanly', () {
      int shakeCount = 0;
      final detector = ShakeDetectorService(
        onShake: () => shakeCount++,
        shakeThreshold: 20.0,
        minSpikes: 2,
      );

      detector.processNetAcceleration(24.0, timestampMs: 1000);
      detector.stopListening();
      expect(detector.isListening, false);
      expect(shakeCount, 0);
    });

    test('Accelerometer shake evidence integrates into Dempster-Shafer SafetyDecisionEngine', () {
      final engine = SafetyDecisionEngine.instance;
      engine.clearAll();

      final dstResult = engine.submitAccelerometerShakeEvidence(
        magnitude: 25.0,
        threshold: 20.0,
        timestamp: DateTime.now(),
      );

      expect(engine.activeEvidences.any((e) => e.source == EvidenceSource.motion), true);
      expect(dstResult.beliefEmergency, greaterThanOrEqualTo(0.70));
      expect(dstResult.assessmentLevel, DstAssessmentLevel.emergency);
    });

    test('BackgroundGuardianService handleShakeEvent escalates SmartSos, feeds DST, and prevents duplicates', () async {
      final settings = SettingsService.instance;
      await settings.init();
      await settings.setShakeSensitivity('medium');

      final service = BackgroundGuardianService.instance;
      service.initialize();

      await service.handleShakeEvent(
        magnitude: 25.0,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        source: 'test_background_shake',
      );

      final smartSos = SmartSosService.instance;
      expect(smartSos.level, SmartSosLevel.emergency);
      expect(smartSos.shouldEscalate, true);
      expect(smartSos.activeIncidentId, isNotNull);
      expect(
        SafetyDecisionEngine.instance.result.assessmentLevel,
        DstAssessmentLevel.emergency,
      );
      expect(
        AIGuardianService.instance.snapshot.movementState,
        MovementSignalState.abnormal,
      );

      // Mark alert dispatched & test duplicate prevention
      smartSos.markAlertDispatched();
      expect(smartSos.isAlertDispatchedForIncident, true);

      await service.handleShakeEvent(
        magnitude: 32.0,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        source: 'duplicate_shake',
      );
      // Original message preserved; duplicate ignored
      expect(smartSos.result.message, contains('25.0 m/s²'));
    });

    test('BackgroundGuardianService stop() keeps service stopped and checkLaunchShakeTrigger handles launch intent', () async {
      bool stopCalled = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bgChannel, (MethodCall call) async {
        if (call.method == 'stop') {
          stopCalled = true;
          return true;
        }
        if (call.method == 'getLaunchShakeDetails') {
          return <String, dynamic>{
            'triggered': true,
            'confirmNow': false,
            'magnitude': 26.0,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
          };
        }
        return false;
      });

      final service = BackgroundGuardianService.instance;
      await service.stop();
      expect(stopCalled, true);
      expect(service.isRunning, false);

      final triggered = await service.checkLaunchShakeTrigger();
      expect(triggered, true);
      expect(SmartSosService.instance.level, SmartSosLevel.emergency);
    });

    test('BackgroundGuardianService provides battery optimization API bindings safely', () async {
      final service = BackgroundGuardianService.instance;
      service.initialize();

      final isIgnored = await service.isBatteryOptimizationIgnored();
      expect(isIgnored, false);

      await service.requestIgnoreBatteryOptimization();
      expect(service.isRunning, false);
    });
  });

  group('SosScreen 5-Second Countdown, Cancellation, Offline & Duplicate Prevention Tests', () {
    testWidgets('Shake SOS shows 5-second countdown and allows clean cancellation', (tester) async {
      final settings = SettingsService.instance;
      await settings.init();
      await settings.setSosCountdown(5);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SosScreen(triggeredByShake: true),
                    ),
                  );
                },
                child: const Text('Open SOS'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open SOS'));
      await tester.pumpAndSettle();

      // Verify 5-second countdown is visible
      expect(find.text('5'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('4'), findsOneWidget);

      // Cancel countdown
      await tester.ensureVisible(find.text('Cancel SOS'));
      await tester.tap(find.text('Cancel SOS'));
      await tester.pumpAndSettle();

      expect(SmartSosService.instance.level, SmartSosLevel.monitoring);
      expect(SmartSosService.instance.isAlertDispatchedForIncident, false);
    });

    testWidgets('5-second countdown completion dispatches SMS offline & without GPS, preventing duplicates', (tester) async {
      SharedPreferences.setMockInitialValues({
        'contacts': ['{"id":"1","name":"Guardian","phone":"9998887776","relationship":"Family","isPrimary":true}'],
      });
      final settings = SettingsService.instance;
      await settings.init();
      await settings.setSosCountdown(5);

      int smsDispatchCount = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(smsChannel, (MethodCall call) async {
        if (call.method == 'sendDirectSms') {
          smsDispatchCount++;
          return true;
        }
        return null;
      });

      // Mock permissions as granted (permission_handler channel)
      const MethodChannel permChannel =
          MethodChannel('flutter.baseflow.com/permissions/methods');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permChannel, (MethodCall call) async {
        if (call.method == 'checkPermissionStatus') {
          return 1; // granted
        }
        return null;
      });

      // Confirm connectivity defaults to offline in test environment
      expect(ConnectivityService.instance.isOffline, true);

      await tester.pumpWidget(
        const MaterialApp(
          home: SosScreen(triggeredByShake: true),
        ),
      );
      await tester.pump();
      expect(find.text('5'), findsOneWidget);

      // Advance full 5 seconds + GPS timeouts (8s + 3s) + async SMS dispatch microtasks
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      for (int i = 0; i < 14; i++) {
        await tester.pump(const Duration(seconds: 1));
      }

      // Verify SMS dispatch occurred exactly once even with no GPS and offline
      expect(smsDispatchCount, 1);
      expect(SmartSosService.instance.isAlertDispatchedForIncident, true);
      expect(find.textContaining('Alert request accepted by telephony stack'), findsOneWidget);

      // Advance past Escape Mode delayed timer cleanly
      await tester.pump(const Duration(seconds: 2));

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permChannel, null);
    });
  });
}
