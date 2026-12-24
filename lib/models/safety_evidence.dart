import 'dart:math';

/// Evidence source identifiers for Dempster–Shafer fusion.
enum EvidenceSource {
  voice('Voice Keyword Detection'),
  motion('Motion & Acceleration Spikes'),
  safeZone('Safe Zone Proximity'),
  transport('Transit / Route Deviation'),
  systemHealth('System Health & Battery');

  final String label;
  const EvidenceSource(this.label);
}

/// Represents a single piece of evidence with Basic Probability Assignment (BPA)
/// over the Frame of Discernment Theta = {EMERGENCY, NOT_EMERGENCY}.
class SafetyEvidence {
  final EvidenceSource source;
  final String sourceId;
  final String type;
  final DateTime timestamp;

  /// Mass m({EMERGENCY}) in [0, 1]
  final double massEmergency;

  /// Mass m({NOT_EMERGENCY}) in [0, 1]
  final double massNotEmergency;

  /// Mass m({EMERGENCY, NOT_EMERGENCY}) / m(Theta) representing uncertainty / ignorance in [0, 1]
  final double massTheta;

  /// Sensor / source reliability coefficient in [0, 1]
  final double reliability;

  /// Whether this evidence event is valid and unexpired
  final bool isValid;

  /// Plain language description of the signal
  final String detail;

  static const double tolerance = 1e-4;

  SafetyEvidence({
    required this.source,
    required this.sourceId,
    required this.type,
    required this.timestamp,
    required this.massEmergency,
    required this.massNotEmergency,
    required this.massTheta,
    this.reliability = 1.0,
    this.isValid = true,
    this.detail = '',
  }) {
    _validate();
  }

  void _validate() {
    if (!massEmergency.isFinite || massEmergency < 0.0 || massEmergency > 1.0) {
      throw ArgumentError('massEmergency must be finite and within [0, 1]. Got: $massEmergency');
    }
    if (!massNotEmergency.isFinite || massNotEmergency < 0.0 || massNotEmergency > 1.0) {
      throw ArgumentError('massNotEmergency must be finite and within [0, 1]. Got: $massNotEmergency');
    }
    if (!massTheta.isFinite || massTheta < 0.0 || massTheta > 1.0) {
      throw ArgumentError('massTheta must be finite and within [0, 1]. Got: $massTheta');
    }
    if (!reliability.isFinite || reliability < 0.0 || reliability > 1.0) {
      throw ArgumentError('reliability must be finite and within [0, 1]. Got: $reliability');
    }

    final sum = massEmergency + massNotEmergency + massTheta;
    if ((sum - 1.0).abs() > tolerance) {
      throw ArgumentError(
        'BPA masses must sum to 1.0 (within $tolerance). Got sum = $sum '
        '(m(E)=$massEmergency, m(~E)=$massNotEmergency, m(Theta)=$massTheta)',
      );
    }
  }

  /// Creates a valid normalized BPA ensuring masses sum exactly to 1.0.
  factory SafetyEvidence.create({
    required EvidenceSource source,
    required String sourceId,
    required String type,
    required DateTime timestamp,
    required double massEmergency,
    required double massNotEmergency,
    required double massTheta,
    double reliability = 1.0,
    bool isValid = true,
    String detail = '',
  }) {
    final clampE = max(0.0, min(1.0, massEmergency));
    final clampNotE = max(0.0, min(1.0, massNotEmergency));
    final clampTheta = max(0.0, min(1.0, massTheta));

    final total = clampE + clampNotE + clampTheta;
    final double finalE;
    final double finalNotE;
    final double finalTheta;

    if (total <= 0.0) {
      finalE = 0.0;
      finalNotE = 0.0;
      finalTheta = 1.0; // Total uncertainty fallback
    } else {
      finalE = clampE / total;
      finalNotE = clampNotE / total;
      finalTheta = clampTheta / total;
    }

    return SafetyEvidence(
      source: source,
      sourceId: sourceId,
      type: type,
      timestamp: timestamp,
      massEmergency: finalE,
      massNotEmergency: finalNotE,
      massTheta: finalTheta,
      reliability: max(0.0, min(1.0, reliability)),
      isValid: isValid,
      detail: detail,
    );
  }

  /// Expresses complete uncertainty m(Theta) = 1.0
  factory SafetyEvidence.uncertain({
    required EvidenceSource source,
    required String sourceId,
    required String type,
    required DateTime timestamp,
    String detail = 'Uncertain / No conclusive signal',
  }) {
    return SafetyEvidence(
      source: source,
      sourceId: sourceId,
      type: type,
      timestamp: timestamp,
      massEmergency: 0.0,
      massNotEmergency: 0.0,
      massTheta: 1.0,
      reliability: 1.0,
      isValid: true,
      detail: detail,
    );
  }

  Map<String, dynamic> toJson() => {
        'source': source.name,
        'sourceId': sourceId,
        'type': type,
        'timestamp': timestamp.toIso8601String(),
        'massEmergency': massEmergency,
        'massNotEmergency': massNotEmergency,
        'massTheta': massTheta,
        'reliability': reliability,
        'isValid': isValid,
        'detail': detail,
      };

  factory SafetyEvidence.fromJson(Map<String, dynamic> json) {
    final sourceName = json['source']?.toString();
    final source = EvidenceSource.values.firstWhere(
      (e) => e.name == sourceName,
      orElse: () => EvidenceSource.systemHealth,
    );

    return SafetyEvidence.create(
      source: source,
      sourceId: json['sourceId']?.toString() ?? 'unknown',
      type: json['type']?.toString() ?? 'Unknown Signal',
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ?? DateTime.now(),
      massEmergency: (json['massEmergency'] as num?)?.toDouble() ?? 0.0,
      massNotEmergency: (json['massNotEmergency'] as num?)?.toDouble() ?? 0.0,
      massTheta: (json['massTheta'] as num?)?.toDouble() ?? 1.0,
      reliability: (json['reliability'] as num?)?.toDouble() ?? 1.0,
      isValid: json['isValid'] as bool? ?? true,
      detail: json['detail']?.toString() ?? '',
    );
  }
}
