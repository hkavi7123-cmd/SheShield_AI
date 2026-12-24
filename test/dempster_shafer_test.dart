import 'package:flutter_test/flutter_test.dart';
import 'package:sheshieldai/models/safety_evidence.dart';
import 'package:sheshieldai/services/dempster_shafer_service.dart';
import 'package:sheshieldai/services/safety_decision_engine.dart';

void main() {
  group('Dempster–Shafer Theory (DST) Mathematical & Model Unit Tests', () {
    final testTime = DateTime(2026, 10, 9, 12, 0, 0);

    test('Valid Basic Probability Assignment (BPA) creation', () {
      final e = SafetyEvidence(
        source: EvidenceSource.voice,
        sourceId: 'voice_1',
        type: 'Voice Keyword',
        timestamp: testTime,
        massEmergency: 0.60,
        massNotEmergency: 0.10,
        massTheta: 0.30,
      );

      expect(e.massEmergency, 0.60);
      expect(e.massNotEmergency, 0.10);
      expect(e.massTheta, 0.30);
      expect(e.massEmergency + e.massNotEmergency + e.massTheta, closeTo(1.0, 1e-5));
    });

    test('Invalid mass sum throws ArgumentError', () {
      expect(
        () => SafetyEvidence(
          source: EvidenceSource.motion,
          sourceId: 'motion_1',
          type: 'Motion Spike',
          timestamp: testTime,
          massEmergency: 0.50,
          massNotEmergency: 0.50,
          massTheta: 0.50, // Sum = 1.50 != 1.0
        ),
        throwsArgumentError,
      );
    });

    test('Negative or non-finite mass throws ArgumentError', () {
      expect(
        () => SafetyEvidence(
          source: EvidenceSource.motion,
          sourceId: 'motion_1',
          type: 'Motion Spike',
          timestamp: testTime,
          massEmergency: -0.10,
          massNotEmergency: 0.60,
          massTheta: 0.50,
        ),
        throwsArgumentError,
      );
    });

    test('SafetyEvidence.create auto-normalizes out-of-range masses', () {
      final e = SafetyEvidence.create(
        source: EvidenceSource.transport,
        sourceId: 'transport_1',
        type: 'Route Deviation',
        timestamp: testTime,
        massEmergency: 0.8,
        massNotEmergency: 0.2,
        massTheta: 0.2, // Sum = 1.2
      );

      expect(e.massEmergency + e.massNotEmergency + e.massTheta, closeTo(1.0, 1e-5));
      expect(e.massEmergency, closeTo(0.8 / 1.2, 1e-4));
      expect(e.massNotEmergency, closeTo(0.2 / 1.2, 1e-4));
      expect(e.massTheta, closeTo(0.2 / 1.2, 1e-4));
    });

    test('Complete Uncertainty m(Theta) = 1.0', () {
      final e = SafetyEvidence.uncertain(
        source: EvidenceSource.systemHealth,
        sourceId: 'sys_1',
        type: 'Uncertain Signal',
        timestamp: testTime,
      );

      expect(e.massEmergency, 0.0);
      expect(e.massNotEmergency, 0.0);
      expect(e.massTheta, 1.0);
    });

    test('Zero-Conflict Evidence Combination (K = 0)', () {
      final e1 = SafetyEvidence(
        source: EvidenceSource.voice,
        sourceId: 'v1',
        type: 'Voice',
        timestamp: testTime,
        massEmergency: 0.60,
        massNotEmergency: 0.00,
        massTheta: 0.40,
      );

      final e2 = SafetyEvidence(
        source: EvidenceSource.motion,
        sourceId: 'm1',
        type: 'Motion',
        timestamp: testTime,
        massEmergency: 0.50,
        massNotEmergency: 0.00,
        massTheta: 0.50,
      );

      final result = DempsterShaferService.combineTwo(e1, e2, evalTime: testTime);

      expect(result.conflictK, closeTo(0.0, 1e-5));
      expect(result.isTotalConflict, isFalse);

      // Unnormalized:
      // m(E) = m1(E)m2(E) + m1(E)m2(Theta) + m1(Theta)m2(E) = 0.6*0.5 + 0.6*0.5 + 0.4*0.5 = 0.3 + 0.3 + 0.2 = 0.8
      // m(~E) = 0
      // m(Theta) = 0.4 * 0.5 = 0.2
      expect(result.massEmergency, closeTo(0.80, 1e-4));
      expect(result.massNotEmergency, closeTo(0.00, 1e-4));
      expect(result.massTheta, closeTo(0.20, 1e-4));

      // Bel(E) = m(E) = 0.80
      // Pl(E) = m(E) + m(Theta) = 0.80 + 0.20 = 1.00
      expect(result.beliefEmergency, closeTo(0.80, 1e-4));
      expect(result.plausibilityEmergency, closeTo(1.00, 1e-4));
    });

    test('Moderate Conflict Evidence Combination', () {
      // Source 1 supports Emergency
      final e1 = SafetyEvidence(
        source: EvidenceSource.voice,
        sourceId: 'v1',
        type: 'Voice',
        timestamp: testTime,
        massEmergency: 0.70,
        massNotEmergency: 0.10,
        massTheta: 0.20,
      );

      // Source 2 supports Not Emergency
      final e2 = SafetyEvidence(
        source: EvidenceSource.safeZone,
        sourceId: 'sz1',
        type: 'Safe Zone',
        timestamp: testTime,
        massEmergency: 0.10,
        massNotEmergency: 0.70,
        massTheta: 0.20,
      );

      final result = DempsterShaferService.combineTwo(e1, e2, evalTime: testTime);

      // K = m1(E)m2(~E) + m1(~E)m2(E) = 0.70*0.70 + 0.10*0.10 = 0.49 + 0.01 = 0.50
      expect(result.conflictK, closeTo(0.50, 1e-4));
      expect(result.isTotalConflict, isFalse);

      // Normalization factor = 1 / (1 - 0.50) = 2.0
      // mUnnorm(E) = 0.7*0.1 + 0.7*0.2 + 0.2*0.1 = 0.07 + 0.14 + 0.02 = 0.23
      // mNorm(E) = 0.23 * 2.0 = 0.46
      expect(result.massEmergency, closeTo(0.46, 1e-4));
      expect(result.beliefEmergency, closeTo(0.46, 1e-4));
    });

    test('Total Conflict Evidence Combination (K = 1.0) Handles Division by Zero Safely', () {
      // Source 1 is 100% Emergency
      final e1 = SafetyEvidence(
        source: EvidenceSource.voice,
        sourceId: 'v1',
        type: 'Voice',
        timestamp: testTime,
        massEmergency: 1.00,
        massNotEmergency: 0.00,
        massTheta: 0.00,
      );

      // Source 2 is 100% Not Emergency
      final e2 = SafetyEvidence(
        source: EvidenceSource.safeZone,
        sourceId: 'sz1',
        type: 'Safe Zone',
        timestamp: testTime,
        massEmergency: 0.00,
        massNotEmergency: 1.00,
        massTheta: 0.00,
      );

      final result = DempsterShaferService.combineTwo(e1, e2, evalTime: testTime);

      // K = 1.0*1.0 + 0*0 = 1.0
      expect(result.conflictK, closeTo(1.00, 1e-4));
      expect(result.isTotalConflict, isTrue);
      expect(result.assessmentLevel, DstAssessmentLevel.inconclusive);
      expect(result.massTheta, 1.0); // Safe fallback to complete uncertainty
      expect(result.massEmergency, 0.0);
    });

    test('Combining Multiple (3+) Evidence Sources', () {
      final e1 = SafetyEvidence(
        source: EvidenceSource.voice,
        sourceId: 'v1',
        type: 'Voice Keyword',
        timestamp: testTime,
        massEmergency: 0.75,
        massNotEmergency: 0.05,
        massTheta: 0.20,
      );

      final e2 = SafetyEvidence(
        source: EvidenceSource.motion,
        sourceId: 'm1',
        type: 'Abnormal Motion Spikes',
        timestamp: testTime,
        massEmergency: 0.70,
        massNotEmergency: 0.05,
        massTheta: 0.25,
      );

      final e3 = SafetyEvidence(
        source: EvidenceSource.transport,
        sourceId: 't1',
        type: 'Route Deviation',
        timestamp: testTime,
        massEmergency: 0.50,
        massNotEmergency: 0.15,
        massTheta: 0.35,
      );

      final result = DempsterShaferService.combineMultiple([e1, e2, e3], evalTime: testTime);

      expect(result.beliefEmergency, greaterThan(0.85));
      expect(result.assessmentLevel, DstAssessmentLevel.emergency);
      expect(result.evidenceSources.length, 3);
    });
  });

  group('SafetyDecisionEngine Integration Tests', () {
    final engine = SafetyDecisionEngine.instance;

    setUp(() {
      engine.clearAll();
    });

    test('Stale evidence (>60s old) is rejected by decision engine', () {
      final oldTime = DateTime.now().subtract(const Duration(seconds: 90));
      final staleEv = engine.createVoiceEvidence(
        isKeywordDetected: true,
        isListening: true,
        timestamp: oldTime,
      );

      engine.submitEvidence(staleEv);

      expect(engine.activeEvidences, isEmpty);
      expect(engine.result.assessmentLevel, DstAssessmentLevel.inconclusive);
    });

    test('Submitting new evidence updates decision assessment', () {
      final now = DateTime.now();

      final voiceEv = engine.createVoiceEvidence(
        isKeywordDetected: true,
        isListening: true,
        timestamp: now,
      );
      engine.submitEvidence(voiceEv);

      expect(engine.activeEvidences.length, 1);
      expect(engine.result.beliefEmergency, greaterThan(0.70));

      final motionEv = engine.createMotionEvidence(
        isAbnormalMovement: true,
        isHighMovement: false,
        timestamp: now,
      );
      engine.submitEvidence(motionEv);

      expect(engine.activeEvidences.length, 2);
      expect(engine.result.assessmentLevel, DstAssessmentLevel.emergency);
    });
  });
}
