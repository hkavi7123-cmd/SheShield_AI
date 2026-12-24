import 'package:flutter_test/flutter_test.dart';
import 'package:sheshieldai/smart_sos_service.dart';
import 'package:sheshieldai/ai_guardian_service.dart';
import 'package:sheshieldai/ai_risk_engine.dart';
import 'package:sheshieldai/services/safety_decision_engine.dart';
import 'package:sheshieldai/services/dempster_shafer_service.dart';
import 'package:sheshieldai/safety_history_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Smart Emergency Response Integration Tests', () {
    late SmartSosService smartSos;

    setUp(() {
      smartSos = SmartSosService.instance;
      smartSos.reset();
      SafetyDecisionEngine.instance.clearAll();
    });

    tearDown(() {
      smartSos.reset();
      SafetyDecisionEngine.instance.clearAll();
    });

    test('SmartSosService escalates to emergency with deduplication guards', () {
      expect(smartSos.level, equals(SmartSosLevel.monitoring));
      expect(smartSos.shouldEscalate, isFalse);
      expect(smartSos.isAlertDispatchedForIncident, isFalse);

      // Escalate to emergency
      smartSos.escalateToEmergency(
        reason: 'DST High Emergency Belief Confirmed',
        riskScore: 98,
      );

      expect(smartSos.level, equals(SmartSosLevel.emergency));
      expect(smartSos.shouldEscalate, isTrue);
      expect(smartSos.activeIncidentId, isNotNull);
      expect(smartSos.isAlertDispatchedForIncident, isFalse);

      final incidentId = smartSos.activeIncidentId;

      // Mark alert dispatched
      smartSos.markAlertDispatched(incidentId: incidentId);
      expect(smartSos.isAlertDispatchedForIncident, isTrue);

      // Subsequent evaluation of high risk should NOT clear or duplicate dispatch lock
      final highRisk = AIRiskResult(
        score: 95,
        level: RiskLevel.emergency,
        title: 'EMERGENCY',
        message: 'High Risk Threat',
        detectedSignals: const ['Voice', 'Motion'],
        calculatedAt: DateTime.now(),
      );
      smartSos.evaluate(highRisk);

      expect(smartSos.level, equals(SmartSosLevel.emergency));
      expect(smartSos.isAlertDispatchedForIncident, isTrue);
      expect(smartSos.activeIncidentId, equals(incidentId));

      // Reset clears incident state and dispatch locks
      smartSos.reset();
      expect(smartSos.level, equals(SmartSosLevel.monitoring));
      expect(smartSos.shouldEscalate, isFalse);
      expect(smartSos.isAlertDispatchedForIncident, isFalse);
      expect(smartSos.activeIncidentId, isNull);
    });

    test('SafetyDecisionEngine DST evidence fusion computes emergency assessment', () {
      final engine = SafetyDecisionEngine.instance;

      // Create strong emergency evidence for voice and motion
      final voiceEvidence = engine.createVoiceEvidence(
        isKeywordDetected: true,
        isListening: true,
        timestamp: DateTime.now(),
        detail: 'Words: help me',
      );
      final motionEvidence = engine.createMotionEvidence(
        isAbnormalMovement: true,
        isHighMovement: false,
        timestamp: DateTime.now(),
      );

      engine.submitEvidence(voiceEvidence);
      engine.submitEvidence(motionEvidence);

      final result = engine.result;
      expect(result.beliefEmergency, greaterThan(0.70));
      expect(result.plausibilityEmergency, greaterThan(0.85));
      expect(result.assessmentLevel, equals(DstAssessmentLevel.emergency));
    });

    test('AIGuardianService manual SOS triggers immediate emergency and SmartSos escalation', () {
      final guardian = AIGuardianService.instance;

      // Trigger manual SOS
      guardian.triggerManualSos(reason: 'Manual Emergency Test');

      expect(guardian.snapshot.state, equals(GuardianState.emergency));
      expect(guardian.snapshot.riskScore, equals(100));
      expect(guardian.snapshot.riskLevel, equals(RiskLevel.emergency));
      expect(SmartSosService.instance.level, equals(SmartSosLevel.emergency));
      expect(SmartSosService.instance.shouldEscalate, isTrue);

      // Cancel manual SOS
      guardian.cancelManualSos();
      SmartSosService.instance.reset();

      expect(SmartSosService.instance.level, equals(SmartSosLevel.monitoring));
      expect(SmartSosService.instance.shouldEscalate, isFalse);
    });

    test('SafetyHistoryService event recording handles SmartSos and Manual SOS events safely', () {
      final history = SafetyHistoryService.instance;

      // Record Smart SOS event
      expect(
        () => history.recordSmartSosEvent(smartSos.result),
        returnsNormally,
      );

      // Record Manual SOS event
      expect(
        () => history.recordManualSos(),
        returnsNormally,
      );

      // Record SOS cancelled event
      expect(
        () => history.recordSosCancelled(),
        returnsNormally,
      );

      // Record Escape mode activated event
      expect(
        () => history.recordEscapeModeActivated(),
        returnsNormally,
      );
    });
  });
}
