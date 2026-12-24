import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheshieldai/services/settings_service.dart';
import 'package:sheshieldai/services/safety_decision_engine.dart';
import 'package:sheshieldai/services/dempster_shafer_service.dart';
import 'package:sheshieldai/smart_sos_service.dart';
import 'package:sheshieldai/screens/emergency_confirmation_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SmartSosService.instance.reset();
  });

  group('Emergency Confirmation & Mode Tests', () {
    test('SettingsService stores and updates emergency confirmation mode and countdown', () async {
      final settings = SettingsService.instance;
      await settings.init();

      // Defaults
      expect(settings.emergencyConfirmationMode, 'auto_dispatch');
      expect(settings.isAutoDispatchEnabled, true);
      expect(settings.emergencyCountdownSeconds, 10);

      // Switch to manual confirmation
      await settings.setEmergencyConfirmationMode('manual_confirmation');
      expect(settings.emergencyConfirmationMode, 'manual_confirmation');
      expect(settings.isAutoDispatchEnabled, false);

      // Switch countdown duration
      await settings.setEmergencyCountdownSeconds(5);
      expect(settings.emergencyCountdownSeconds, 5);
      await settings.setEmergencyCountdownSeconds(15);
      expect(settings.emergencyCountdownSeconds, 15);
    });

    testWidgets('EmergencyConfirmationScreen renders countdown, trigger reason, and buttons', (tester) async {
      final settings = SettingsService.instance;
      await settings.init();
      await settings.setEmergencyConfirmationMode('auto_dispatch');
      await settings.setEmergencyCountdownSeconds(10);

      await tester.pumpWidget(
        const MaterialApp(
          home: EmergencyConfirmationScreen(
            triggerReason: "High-Intensity Shake Detected",
            riskScore: 95,
          ),
        ),
      );

      // Verify header and badge
      expect(find.text("POSSIBLE EMERGENCY DETECTED"), findsOneWidget);
      expect(find.text("High-Intensity Shake Detected"), findsOneWidget);

      // Verify buttons
      expect(find.text("🚨 SEND SOS NOW"), findsOneWidget);
      expect(find.text("✅ I'M SAFE — CANCEL ALARM"), findsOneWidget);

      // Verify countdown dial text
      expect(find.text("10"), findsOneWidget);
      expect(find.text("SECONDS TO SOS"), findsOneWidget);

      // Pump 1 second
      await tester.pump(const Duration(seconds: 1));
      expect(find.text("9"), findsOneWidget);

      // Tap Cancel button
      await tester.tap(find.text("✅ I'M SAFE — CANCEL ALARM"));
      await tester.pump(const Duration(milliseconds: 300));

      // Verify incident reset on cancel
      expect(SmartSosService.instance.level, SmartSosLevel.monitoring);
    });

    testWidgets('EmergencyConfirmationScreen in manual_confirmation mode shows awaiting text', (tester) async {
      final settings = SettingsService.instance;
      await settings.init();
      await settings.setEmergencyConfirmationMode('manual_confirmation');

      await tester.pumpWidget(
        const MaterialApp(
          home: EmergencyConfirmationScreen(
            triggerReason: "Acoustic Keyword Detected",
            riskScore: 90,
          ),
        ),
      );

      expect(find.text("AWAITING CONFIRMATION"), findsOneWidget);
      expect(find.textContaining("Manual confirmation required"), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));

      // Tap Cancel
      await tester.tap(find.text("✅ I'M SAFE — CANCEL ALARM"));
      await tester.pump(const Duration(milliseconds: 300));
    });
  });

  group('Dempster-Shafer Multi-Signal vs Ambiguous Single-Signal Tests', () {
    test('Ambiguous single motion signal is not elevated to emergency when in safe zone', () {
      final engine = SafetyDecisionEngine.instance;
      engine.clearAll();

      final now = DateTime.now();

      // Evidence 1: Light / moderate high movement (running or walking briskly)
      final motionEvidence = engine.createMotionEvidence(
        isAbnormalMovement: false,
        isHighMovement: true,
        timestamp: now,
      );

      // Evidence 2: User is inside verified Safe Zone (Home/Campus)
      final safeZoneEvidence = engine.createSafeZoneEvidence(
        isInsideSafeZone: true,
        isOutsideSafeZone: false,
        timestamp: now,
      );

      engine.submitEvidence(motionEvidence);
      engine.submitEvidence(safeZoneEvidence);

      final result = engine.result;

      // Safe zone evidence suppresses false alarm; assessment is NOT emergency
      expect(result.assessmentLevel, isNot(DstAssessmentLevel.emergency));
      expect(result.beliefEmergency < 0.5, true);
    });

    test('Correlated multi-signal (violent shake + distress voice) confirms Emergency Assessment', () {
      final engine = SafetyDecisionEngine.instance;
      engine.clearAll();

      final now = DateTime.now();

      // Evidence 1: Abnormal violent motion / struggle
      final motionEvidence = engine.createMotionEvidence(
        isAbnormalMovement: true,
        isHighMovement: true,
        timestamp: now,
      );

      // Evidence 2: Verified voice distress keyword ("Help", "SOS")
      final voiceEvidence = engine.createVoiceEvidence(
        isKeywordDetected: true,
        isListening: true,
        timestamp: now,
      );

      engine.submitEvidence(motionEvidence);
      engine.submitEvidence(voiceEvidence);

      final result = engine.result;

      // Evidence fusion yields high belief in emergency
      expect(result.beliefEmergency >= 0.70, true);
      expect(result.assessmentLevel, DstAssessmentLevel.emergency);
    });
  });
}
