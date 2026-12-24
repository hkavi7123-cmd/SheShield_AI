import 'dart:math';
import '../models/safety_evidence.dart';

/// Assessment classification derived from DST belief fusion.
enum DstAssessmentLevel {
  safe('SAFE', '🟢', 'Safety signals indicate normal conditions with high belief in safety.'),
  attention('ATTENTION', '🟡', 'Low emergency belief detected; situational awareness recommended.'),
  warning('WARNING', '🟠', 'Moderate emergency belief supported by multiple evidence sources.'),
  emergency('EMERGENCY', '🔴', 'High emergency belief and plausibility confirmed by evidence fusion.'),
  inconclusive('INCONCLUSIVE', '⚪', 'Insufficient evidence or high conflict between sensor signals.');

  final String label;
  final String emoji;
  final String description;

  const DstAssessmentLevel(this.label, this.emoji, this.description);
}

/// Holds combined Dempster–Shafer mass assignment and belief values over
/// Theta = {EMERGENCY, NOT_EMERGENCY}.
class DSTResult {
  /// Combined mass m({EMERGENCY})
  final double massEmergency;

  /// Combined mass m({NOT_EMERGENCY})
  final double massNotEmergency;

  /// Combined mass m(Theta) representing uncertainty / ignorance
  final double massTheta;

  /// Belief Bel({EMERGENCY}) = m({EMERGENCY})
  final double beliefEmergency;

  /// Plausibility Pl({EMERGENCY}) = m({EMERGENCY}) + m(Theta) = 1 - m({NOT_EMERGENCY})
  final double plausibilityEmergency;

  /// Belief Bel({NOT_EMERGENCY}) = m({NOT_EMERGENCY})
  final double beliefNotEmergency;

  /// Plausibility Pl({NOT_EMERGENCY}) = m({NOT_EMERGENCY}) + m(Theta)
  final double plausibilityNotEmergency;

  /// Conflict coefficient K in [0, 1]
  final double conflictK;

  /// True if sources were in total or near-total conflict (K >= 1.0 - epsilon)
  final bool isTotalConflict;

  /// Derived safety classification
  final DstAssessmentLevel assessmentLevel;

  /// Evidence sources combined in this assessment
  final List<SafetyEvidence> evidenceSources;

  /// Evaluation timestamp
  final DateTime timestamp;

  /// Plain language mathematical rationale
  final String explanation;

  const DSTResult({
    required this.massEmergency,
    required this.massNotEmergency,
    required this.massTheta,
    required this.beliefEmergency,
    required this.plausibilityEmergency,
    required this.beliefNotEmergency,
    required this.plausibilityNotEmergency,
    required this.conflictK,
    required this.isTotalConflict,
    required this.assessmentLevel,
    required this.evidenceSources,
    required this.timestamp,
    required this.explanation,
  });

  /// Neutral / empty result representing complete uncertainty before any evidence is processed.
  factory DSTResult.neutral({List<SafetyEvidence> sources = const []}) {
    return DSTResult(
      massEmergency: 0.0,
      massNotEmergency: 0.0,
      massTheta: 1.0,
      beliefEmergency: 0.0,
      plausibilityEmergency: 1.0,
      beliefNotEmergency: 0.0,
      plausibilityNotEmergency: 1.0,
      conflictK: 0.0,
      isTotalConflict: false,
      assessmentLevel: DstAssessmentLevel.inconclusive,
      evidenceSources: sources,
      timestamp: DateTime.now(),
      explanation: 'No sensor evidence available. Complete uncertainty m(Theta) = 1.0.',
    );
  }
}

/// Pure Dart service implementing Dempster–Shafer Evidence Theory mathematics over
/// Frame of Discernment Theta = {EMERGENCY, NOT_EMERGENCY}.
///
/// Mathematical Definitions:
/// - Frame of Discernment Theta = {E, ~E}
/// - Focal Elements: {E} (Emergency), {~E} (Not Emergency), Theta = {E, ~E} (Uncertainty)
/// - Basic Probability Assignment (BPA) m: 2^Theta -> [0, 1] with sum_{A in 2^Theta} m(A) = 1.0
/// - Conflict K = sum_{A inter B = empty} m1(A) * m2(B)
///              = m1(E)*m2(~E) + m1(~E)*m2(E)
/// - Dempster's Rule of Combination: m12(C) = sum_{A inter B = C} m1(A)*m2(B) / (1 - K)
/// - Bel(A) = sum_{B subseteq A} m(B) => Bel(E) = m(E)
/// - Pl(A) = sum_{B inter A != empty} m(B) = 1 - Bel(A^c) => Pl(E) = m(E) + m(Theta)
class DempsterShaferService {
  static const double epsilon = 1e-6;

  /// Calculates Dempster's combination of two independent BPA mass functions.
  ///
  /// Safe handling for total conflict K = 1.0 without dividing by zero.
  static DSTResult combineTwo(
    SafetyEvidence e1,
    SafetyEvidence e2, {
    DateTime? evalTime,
  }) {
    final m1E = _clamp(e1.massEmergency);
    final m1NotE = _clamp(e1.massNotEmergency);
    final m1Theta = _clamp(e1.massTheta);

    final m2E = _clamp(e2.massEmergency);
    final m2NotE = _clamp(e2.massNotEmergency);
    final m2Theta = _clamp(e2.massTheta);

    // 1. Calculate Conflict Coefficient K
    // Disjoint intersections: {E} inter {~E} = empty, {~E} inter {E} = empty
    final double K = (m1E * m2NotE) + (m1NotE * m2E);
    final clampedK = _clamp(K);

    final now = evalTime ?? DateTime.now();

    // 2. Handle Total or Near-Total Conflict (K >= 1.0 - epsilon)
    if (clampedK >= (1.0 - epsilon)) {
      return DSTResult(
        massEmergency: 0.0,
        massNotEmergency: 0.0,
        massTheta: 1.0,
        beliefEmergency: 0.0,
        plausibilityEmergency: 1.0,
        beliefNotEmergency: 0.0,
        plausibilityNotEmergency: 1.0,
        conflictK: clampedK,
        isTotalConflict: true,
        assessmentLevel: DstAssessmentLevel.inconclusive,
        evidenceSources: [e1, e2],
        timestamp: now,
        explanation: 'Total conflict detected between ${e1.source.label} and ${e2.source.label} (K = ${clampedK.toStringAsFixed(4)} >= 1.0). Dempster normalization skipped safely to prevent division by zero.',
      );
    }

    // 3. Calculate Unnormalized Masses for intersections
    // Intersections resulting in {E}:
    // {E} inter {E} = {E}, {E} inter Theta = {E}, Theta inter {E} = {E}
    final double mUnnormE = (m1E * m2E) + (m1E * m2Theta) + (m1Theta * m2E);

    // Intersections resulting in {~E}:
    // {~E} inter {~E} = {~E}, {~E} inter Theta = {~E}, Theta inter {~E} = {~E}
    final double mUnnormNotE = (m1NotE * m2NotE) + (m1NotE * m2Theta) + (m1Theta * m2NotE);

    // Intersections resulting in Theta:
    // Theta inter Theta = Theta
    final double mUnnormTheta = m1Theta * m2Theta;

    // 4. Apply Dempster's Normalization Factor: 1 / (1 - K)
    final double normalizationFactor = 1.0 / (1.0 - clampedK);

    final double normE = _clamp(mUnnormE * normalizationFactor);
    final double normNotE = _clamp(mUnnormNotE * normalizationFactor);
    final double normTheta = _clamp(mUnnormTheta * normalizationFactor);

    // Re-normalize strictly to sum to 1.0 (protecting against micro floating-point drift)
    final double sum = normE + normNotE + normTheta;
    final double finalE = sum > 0 ? normE / sum : 0.0;
    final double finalNotE = sum > 0 ? normNotE / sum : 0.0;
    final double finalTheta = sum > 0 ? normTheta / sum : 1.0;

    // 5. Calculate Belief and Plausibility
    final double beliefE = finalE; // Bel(E) = m(E)
    final double plausibilityE = _clamp(finalE + finalTheta); // Pl(E) = m(E) + m(Theta) = 1 - m(~E)

    final double beliefNotE = finalNotE; // Bel(~E) = m(~E)
    final double plausibilityNotE = _clamp(finalNotE + finalTheta); // Pl(~E) = m(~E) + m(Theta) = 1 - m(E)

    // 6. Determine Assessment Level
    final level = _determineAssessmentLevel(
      beliefEmergency: beliefE,
      plausibilityEmergency: plausibilityE,
      conflictK: clampedK,
    );

    final explanation = _buildExplanation(
      e1: e1,
      e2: e2,
      finalE: finalE,
      finalNotE: finalNotE,
      finalTheta: finalTheta,
      conflictK: clampedK,
      level: level,
    );

    return DSTResult(
      massEmergency: finalE,
      massNotEmergency: finalNotE,
      massTheta: finalTheta,
      beliefEmergency: beliefE,
      plausibilityEmergency: plausibilityE,
      beliefNotEmergency: beliefNotE,
      plausibilityNotEmergency: plausibilityNotE,
      conflictK: clampedK,
      isTotalConflict: false,
      assessmentLevel: level,
      evidenceSources: [e1, e2],
      timestamp: now,
      explanation: explanation,
    );
  }

  /// Combines an arbitrary list of independent evidence sources sequentially using Dempster's rule.
  static DSTResult combineMultiple(
    List<SafetyEvidence> evidences, {
    DateTime? evalTime,
  }) {
    final validEvidences = evidences.where((e) => e.isValid).toList();
    if (validEvidences.isEmpty) {
      return DSTResult.neutral();
    }

    if (validEvidences.length == 1) {
      final single = validEvidences.first;
      final bE = single.massEmergency;
      final plE = _clamp(single.massEmergency + single.massTheta);
      final level = _determineAssessmentLevel(
        beliefEmergency: bE,
        plausibilityEmergency: plE,
        conflictK: 0.0,
      );

      return DSTResult(
        massEmergency: single.massEmergency,
        massNotEmergency: single.massNotEmergency,
        massTheta: single.massTheta,
        beliefEmergency: bE,
        plausibilityEmergency: plE,
        beliefNotEmergency: single.massNotEmergency,
        plausibilityNotEmergency: _clamp(single.massNotEmergency + single.massTheta),
        conflictK: 0.0,
        isTotalConflict: false,
        assessmentLevel: level,
        evidenceSources: validEvidences,
        timestamp: evalTime ?? DateTime.now(),
        explanation: 'Single evidence source evaluated (${single.source.label}). Bel(E) = ${(bE * 100).toStringAsFixed(1)}%, Pl(E) = ${(plE * 100).toStringAsFixed(1)}%.',
      );
    }

    // Combine sequentially: m_accumulated = m1 (+) m2 (+) m3 ...
    DSTResult accumulated = combineTwo(validEvidences[0], validEvidences[1], evalTime: evalTime);

    for (int i = 2; i < validEvidences.length; i++) {
      if (accumulated.isTotalConflict) {
        break;
      }
      final currentEvidence = validEvidences[i];
      final accumAsEvidence = SafetyEvidence.create(
        source: EvidenceSource.systemHealth,
        sourceId: 'accumulated_$i',
        type: 'Combined Prior Evidence',
        timestamp: accumulated.timestamp,
        massEmergency: accumulated.massEmergency,
        massNotEmergency: accumulated.massNotEmergency,
        massTheta: accumulated.massTheta,
      );

      accumulated = combineTwo(accumAsEvidence, currentEvidence, evalTime: evalTime);
    }

    return DSTResult(
      massEmergency: accumulated.massEmergency,
      massNotEmergency: accumulated.massNotEmergency,
      massTheta: accumulated.massTheta,
      beliefEmergency: accumulated.beliefEmergency,
      plausibilityEmergency: accumulated.plausibilityEmergency,
      beliefNotEmergency: accumulated.beliefNotEmergency,
      plausibilityNotEmergency: accumulated.plausibilityNotEmergency,
      conflictK: accumulated.conflictK,
      isTotalConflict: accumulated.isTotalConflict,
      assessmentLevel: accumulated.assessmentLevel,
      evidenceSources: validEvidences,
      timestamp: evalTime ?? DateTime.now(),
      explanation: accumulated.explanation,
    );
  }

  /// Categorizes fused belief into a decision support level.
  static DstAssessmentLevel _determineAssessmentLevel({
    required double beliefEmergency,
    required double plausibilityEmergency,
    required double conflictK,
  }) {
    if (conflictK >= 0.75) {
      return DstAssessmentLevel.inconclusive;
    }
    if (beliefEmergency >= 0.70) {
      return DstAssessmentLevel.emergency;
    }
    if (beliefEmergency >= 0.45) {
      return DstAssessmentLevel.warning;
    }
    if (beliefEmergency >= 0.20 || plausibilityEmergency >= 0.65) {
      return DstAssessmentLevel.attention;
    }
    return DstAssessmentLevel.safe;
  }

  static String _buildExplanation({
    required SafetyEvidence e1,
    required SafetyEvidence e2,
    required double finalE,
    required double finalNotE,
    required double finalTheta,
    required double conflictK,
    required DstAssessmentLevel level,
  }) {
    final conflictText = conflictK > 0.4
        ? 'High signal conflict (K = ${(conflictK * 100).toStringAsFixed(1)}%). '
        : conflictK > 0.1
            ? 'Moderate signal conflict (K = ${(conflictK * 100).toStringAsFixed(1)}%). '
            : 'Low signal conflict (K = ${(conflictK * 100).toStringAsFixed(1)}%). ';

    return '$conflictText Combined evidence from ${e1.source.label} & ${e2.source.label} yields Bel(E) = ${(finalE * 100).toStringAsFixed(1)}%, Pl(E) = ${((finalE + finalTheta) * 100).toStringAsFixed(1)}%, Uncertainty m(Theta) = ${(finalTheta * 100).toStringAsFixed(1)}%. Result: ${level.label}.';
  }

  static double _clamp(double val) => max(0.0, min(1.0, val.isNaN ? 0.0 : val));
}
