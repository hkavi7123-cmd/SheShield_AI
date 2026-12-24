import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheshieldai/ai_guardian_screen.dart';
import 'package:sheshieldai/models/safety_evidence.dart';
import 'package:sheshieldai/services/safety_decision_engine.dart';

void main() {
  group('AIGuardianScreen UI & Dempster–Shafer Integration Tests', () {
    setUp(() {
      SafetyDecisionEngine.instance.clearAll();
    });

    testWidgets('Renders all primary AI Guardian sections in light mode',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIGuardianScreen(),
        ),
      );
      await tester.pump();

      // 1. Header & Live Status
      expect(find.text('AI Guardian'), findsOneWidget);
      expect(find.textContaining('MONITORING'), findsOneWidget);

      // 2. Circular Situational Assessment Hero
      expect(find.text('SITUATIONAL ASSESSMENT'), findsOneWidget);
      expect(find.text('INCONCLUSIVE'), findsAtLeastNWidgets(1));

      // 3. Dempster–Shafer Evidence Fusion Section & Gauges
      expect(find.text('DEMPSTER–SHAFER EVIDENCE FUSION'), findsOneWidget);
      expect(find.text('Belief Bel(E)'), findsOneWidget);
      expect(find.text('Plausibility Pl(E)'), findsOneWidget);
      expect(find.text('Uncertainty m(Θ)'), findsOneWidget);
      expect(find.text('Conflict Metric K'), findsOneWidget);

      // 4. Four Visually Distinct Evidence Cards
      expect(find.text('EVIDENCE SOURCES'), findsOneWidget);
      expect(find.text('VOICE DETECTION'), findsOneWidget);
      expect(find.text('MOTION & IMPACT'), findsOneWidget);
      expect(find.text('SAFE ZONE'), findsOneWidget);
      expect(find.text('ROUTE STATUS'), findsOneWidget);

      // 5. Expandable Evidence Details Section
      expect(find.text('Evidence Details & Contributions'), findsOneWidget);

      // 6. AI Risk Engine Card
      expect(find.text('AI Risk Engine'), findsOneWidget);

      // 7. Action Buttons
      expect(find.textContaining('PROTECTION'), findsAtLeastNWidgets(1));
      expect(find.text('TRIGGER MANUAL SOS'), findsOneWidget);
    });

    testWidgets('Renders cleanly in dark theme mode without overflows',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const AIGuardianScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('AI Guardian'), findsOneWidget);
      expect(find.text('DEMPSTER–SHAFER EVIDENCE FUSION'), findsOneWidget);
      expect(find.text('TRIGGER MANUAL SOS'), findsOneWidget);
    });

    testWidgets('Reflects active Dempster–Shafer evidence and updates gauges',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIGuardianScreen(),
        ),
      );
      await tester.pump();

      // Submit emergency evidence
      final now = DateTime.now();
      SafetyDecisionEngine.instance.submitEvidence(
        SafetyEvidence.create(
          source: EvidenceSource.voice,
          sourceId: 'voice_detector',
          type: 'Voice Keyword Detection',
          timestamp: now,
          massEmergency: 0.80,
          massNotEmergency: 0.05,
          massTheta: 0.15,
          detail: 'Emergency keyword detected',
        ),
      );
      await tester.pump();

      // Verify belief Bel(E) elevated
      final result = SafetyDecisionEngine.instance.result;
      expect(result.beliefEmergency, closeTo(0.80, 0.05));

      // Circular indicator now shows updated assessment
      expect(find.text(result.assessmentLevel.label), findsAtLeastNWidgets(1));
      expect(find.text('Bel(E): ${(result.beliefEmergency * 100).toStringAsFixed(1)}%'),
          findsAtLeastNWidgets(1));
    });
  });
}
