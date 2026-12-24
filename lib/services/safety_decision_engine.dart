import 'package:flutter/foundation.dart';

import '../models/safety_evidence.dart';
import 'dempster_shafer_service.dart';

/// Central Safety Decision Engine utilizing Dempster–Shafer Evidence Theory
/// to combine multi-sensor safety signals into a belief-based situational assessment.
class SafetyDecisionEngine extends ChangeNotifier {
  SafetyDecisionEngine._internal();
  static final SafetyDecisionEngine instance = SafetyDecisionEngine._internal();

  /// Maximum age of evidence before it is considered stale (60 seconds)
  static const Duration maxEvidenceAge = Duration(seconds: 60);

  /// Currently active evidence items by source identifier
  final Map<EvidenceSource, SafetyEvidence> _activeEvidence = {};

  /// Latest computed DST Assessment result
  DSTResult _latestResult = DSTResult.neutral();

  DSTResult get result => _latestResult;
  List<SafetyEvidence> get activeEvidences => _activeEvidence.values.toList();

  /// Converts incoming sensor signal parameters into structured [SafetyEvidence]
  /// and triggers evidence fusion update.
  void submitEvidence(SafetyEvidence evidence) {
    if (!evidence.isValid) return;

    // Filter out stale evidence
    final now = DateTime.now();
    if (now.difference(evidence.timestamp) > maxEvidenceAge) {
      debugPrint('SafetyDecisionEngine → Rejected stale evidence from ${evidence.source.label}');
      return;
    }

    _activeEvidence[evidence.source] = evidence;
    _evaluate();
  }

  /// Removes evidence for a specific source
  void removeEvidence(EvidenceSource source) {
    if (_activeEvidence.remove(source) != null) {
      _evaluate();
    }
  }

  /// Clears all evidence and resets to neutral state
  void clearAll() {
    _activeEvidence.clear();
    _latestResult = DSTResult.neutral();
    notifyListeners();
  }

  /// Runs Dempster's combination rule over all valid, non-stale active evidence items
  void _evaluate() {
    final now = DateTime.now();

    // Remove any stale evidence items
    _activeEvidence.removeWhere(
      (source, evidence) => now.difference(evidence.timestamp) > maxEvidenceAge,
    );

    final validList = _activeEvidence.values.toList();
    if (validList.isEmpty) {
      _latestResult = DSTResult.neutral();
    } else {
      _latestResult = DempsterShaferService.combineMultiple(validList, evalTime: now);
    }

    notifyListeners();
  }

  // ===========================================================================
  // SIGNAL MAPPING POLICIES (BPA Generators)
  // ===========================================================================

  /// Maps Voice Keyword Detection state to SafetyEvidence BPA
  SafetyEvidence createVoiceEvidence({
    required bool isKeywordDetected,
    required bool isListening,
    required DateTime timestamp,
    String? detail,
  }) {
    final double mE;
    final double mNotE;
    final double mTheta;

    if (isKeywordDetected) {
      // Emergency phrase detected (e.g. "Help", "SOS", "Save me").
      // High mass to Emergency, low to NotEmergency, 0.20 to Theta for STT uncertainty.
      mE = 0.75;
      mNotE = 0.05;
      mTheta = 0.20;
    } else if (isListening) {
      // Voice detection active, no keyword detected yet.
      mE = 0.00;
      mNotE = 0.40;
      mTheta = 0.60;
    } else {
      mE = 0.00;
      mNotE = 0.70;
      mTheta = 0.30;
    }

    return SafetyEvidence.create(
      source: EvidenceSource.voice,
      sourceId: 'voice_detector',
      type: 'Voice Keyword Detection',
      timestamp: timestamp,
      massEmergency: mE,
      massNotEmergency: mNotE,
      massTheta: mTheta,
      reliability: 0.85,
      detail: detail ?? (isKeywordDetected ? "Emergency Keyword ('Help'/'SOS') Detected" : "Normal Voice Environment"),
    );
  }

  /// Maps Accelerometer Motion & Struggle state to SafetyEvidence BPA
  SafetyEvidence createMotionEvidence({
    required bool isAbnormalMovement,
    required bool isHighMovement,
    required DateTime timestamp,
    String? detail,
  }) {
    final double mE;
    final double mNotE;
    final double mTheta;

    if (isAbnormalMovement) {
      // Sudden violent multi-spike acceleration or impact.
      mE = 0.70;
      mNotE = 0.05;
      mTheta = 0.25;
    } else if (isHighMovement) {
      // Fast motion / running.
      mE = 0.35;
      mNotE = 0.25;
      mTheta = 0.40;
    } else {
      // Normal resting / walking.
      mE = 0.00;
      mNotE = 0.65;
      mTheta = 0.35;
    }

    return SafetyEvidence.create(
      source: EvidenceSource.motion,
      sourceId: 'accelerometer_sensor',
      type: 'Motion & Struggle Detection',
      timestamp: timestamp,
      massEmergency: mE,
      massNotEmergency: mNotE,
      massTheta: mTheta,
      reliability: 0.90,
      detail: detail ?? (isAbnormalMovement ? "Abnormal Multi-Spike Acceleration Impact" : "Stable Motion Pattern"),
    );
  }

  /// Integrates raw accelerometer shake telemetry into the Dempster-Shafer
  /// evidence fusion engine without replacing the existing DST pipeline.
  DSTResult submitAccelerometerShakeEvidence({
    required double magnitude,
    required double threshold,
    DateTime? timestamp,
    String sourceId = 'native_accelerometer_shake',
  }) {
    final evalTime = timestamp ?? DateTime.now();
    final safeThreshold = threshold > 0 ? threshold : 20.0;
    final ratio = magnitude / safeThreshold;

    final SafetyEvidence evidence;
    if (magnitude >= safeThreshold) {
      // Multi-spike shake pattern confirmed above user-configured threshold.
      final double mE = ratio >= 1.5 ? 0.80 : 0.72;
      const double mNotE = 0.05;
      final double mTheta = 1.0 - mE - mNotE;
      evidence = SafetyEvidence.create(
        source: EvidenceSource.motion,
        sourceId: sourceId,
        type: 'Accelerometer Shake Pattern',
        timestamp: evalTime,
        massEmergency: mE,
        massNotEmergency: mNotE,
        massTheta: mTheta,
        reliability: ratio >= 1.5 ? 0.92 : 0.90,
        detail:
            'Emergency shake pattern (${magnitude.toStringAsFixed(1)} m/s² vs ${safeThreshold.toStringAsFixed(0)} m/s² threshold)',
      );
    } else {
      evidence = createMotionEvidence(
        isAbnormalMovement: false,
        isHighMovement: ratio >= 0.7,
        timestamp: evalTime,
        detail: 'Accelerometer motion (${magnitude.toStringAsFixed(1)} m/s²)',
      );
    }

    submitEvidence(evidence);
    return _latestResult;
  }

  /// Maps Safe Zone state to SafetyEvidence BPA
  SafetyEvidence createSafeZoneEvidence({
    required bool isInsideSafeZone,
    required bool isOutsideSafeZone,
    required DateTime timestamp,
    String? zoneName,
  }) {
    final double mE;
    final double mNotE;
    final double mTheta;

    if (isInsideSafeZone) {
      mE = 0.00;
      mNotE = 0.75;
      mTheta = 0.25;
    } else if (isOutsideSafeZone) {
      mE = 0.30;
      mNotE = 0.30;
      mTheta = 0.40;
    } else {
      mE = 0.00;
      mNotE = 0.00;
      mTheta = 1.00; // Complete uncertainty
    }

    return SafetyEvidence.create(
      source: EvidenceSource.safeZone,
      sourceId: 'safe_zone_monitor',
      type: 'Safe Zone Proximity',
      timestamp: timestamp,
      massEmergency: mE,
      massNotEmergency: mNotE,
      massTheta: mTheta,
      reliability: 0.95,
      detail: isInsideSafeZone ? "Inside Verified Safe Zone ($zoneName)" : "Outside Configured Safe Zone",
    );
  }

  /// Maps Route Deviation state to SafetyEvidence BPA
  SafetyEvidence createRouteEvidence({
    required bool isUnexpectedRoute,
    required DateTime timestamp,
    String? detail,
  }) {
    final double mE;
    final double mNotE;
    final double mTheta;

    if (isUnexpectedRoute) {
      mE = 0.50;
      mNotE = 0.15;
      mTheta = 0.35;
    } else {
      mE = 0.00;
      mNotE = 0.60;
      mTheta = 0.40;
    }

    return SafetyEvidence.create(
      source: EvidenceSource.transport,
      sourceId: 'transit_route_monitor',
      type: 'Route & Transit Monitoring',
      timestamp: timestamp,
      massEmergency: mE,
      massNotEmergency: mNotE,
      massTheta: mTheta,
      reliability: 0.80,
      detail: detail ?? (isUnexpectedRoute ? "Unexpected Route Deviation Detected" : "Normal Transit Route"),
    );
  }
}
