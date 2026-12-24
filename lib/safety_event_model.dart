import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Types of safety events that can be recorded in the timeline.
enum SafetyEventType {
  /// Routine safe monitoring check-in.
  safeMonitoring,

  /// Risk score changed to a new level.
  riskScoreChange,

  /// Unexpected route deviation detected by GPS/Route analysis.
  unexpectedRoute,

  /// Abnormal/violent movement detected by accelerometer.
  abnormalMovement,

  /// Emergency voice keyword detected (e.g. "Help", "SOS").
  emergencyVoice,

  /// Suspicious transport behaviour detected.
  suspiciousTransport,

  /// Smart SOS escalated to WARNING level.
  smartSosWarning,

  /// Smart SOS escalated to PREPARE level.
  smartSosPrepare,

  /// Smart SOS escalated to EMERGENCY level.
  smartSosEmergency,

  /// User manually triggered SOS.
  manualSosTriggered,

  /// User cancelled an active SOS.
  sosCancelled,

  /// Emergency Escape Mode was activated.
  emergencyEscapeActivated,

  /// A new Safe Zone was created.
  safeZoneCreated,

  /// User entered a configured Safe Zone.
  safeZoneEnter,

  /// User exited a configured Safe Zone.
  safeZoneExit,

  /// A Safe Zone was enabled.
  safeZoneEnabled,

  /// A Safe Zone was disabled.
  safeZoneDisabled,

  /// User started live location sharing with trusted contacts.
  locationSharingStarted,

  /// User stopped live location sharing.
  locationSharingStopped,
}

/// A single safety event in the user's Safety Timeline.
///
/// Supports Firestore serialization/deserialization with
/// null-safe fields and server timestamp handling.
class SafetyEvent {
  final String eventId;
  final String? userId;
  final SafetyEventType eventType;
  final String title;
  final String description;
  final int riskScore;
  final String riskLevel;
  final List<String> detectedSignals;
  final DateTime timestamp;

  SafetyEvent({
    String? eventId,
    this.userId,
    required this.eventType,
    required this.title,
    required this.description,
    required this.riskScore,
    required this.riskLevel,
    required this.detectedSignals,
    required this.timestamp,
  }) : eventId = eventId ?? _newEventId();

  static String _newEventId() {
    final random = Random.secure();
    final suffix = List<int>.generate(16, (_) => random.nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  // ---------------------------------------------------------------------------
  // FIRESTORE SERIALIZATION
  // ---------------------------------------------------------------------------

  /// Converts this event to a Firestore-compatible map.
  ///
  /// Uses [FieldValue.serverTimestamp] for the `serverTimestamp` field
  /// so Firestore records its own authoritative time. The local
  /// `timestamp` is also stored for offline/display use.
  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'eventType': eventType.name,
      'title': title,
      'description': description,
      'riskScore': riskScore,
      'riskLevel': riskLevel,
      'detectedSignals': detectedSignals,
      'timestamp': Timestamp.fromDate(timestamp),
      'serverTimestamp': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toLocalMap() => {
        'eventId': eventId,
        'userId': userId,
        'eventType': eventType.name,
        'title': title,
        'description': description,
        'riskScore': riskScore,
        'riskLevel': riskLevel,
        'detectedSignals': detectedSignals,
        'timestamp': timestamp.toIso8601String(),
      };

  factory SafetyEvent.fromLocalMap(Map<String, dynamic> data) {
    final typeName = data['eventType']?.toString();
    final type = SafetyEventType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => SafetyEventType.safeMonitoring,
    );
    final signals = data['detectedSignals'];
    return SafetyEvent(
      eventId: data['eventId']?.toString(),
      userId: data['userId']?.toString(),
      eventType: type,
      title: data['title']?.toString() ?? '',
      description: data['description']?.toString() ?? '',
      riskScore: (data['riskScore'] as num?)?.toInt() ?? 0,
      riskLevel: data['riskLevel']?.toString() ?? 'SAFE',
      detectedSignals: signals is List
          ? signals.map((value) => value.toString()).toList()
          : const [],
      timestamp: DateTime.tryParse(data['timestamp']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  /// Creates a [SafetyEvent] from a Firestore document snapshot.
  factory SafetyEvent.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};

    // Parse eventType safely.
    SafetyEventType parsedType = SafetyEventType.safeMonitoring;
    final String? typeStr = data['eventType'] as String?;
    if (typeStr != null) {
      for (final t in SafetyEventType.values) {
        if (t.name == typeStr) {
          parsedType = t;
          break;
        }
      }
    }

    // Parse timestamp safely (Firestore Timestamp or null).
    DateTime parsedTimestamp = DateTime.now();
    final dynamic ts = data['serverTimestamp'] ?? data['timestamp'];
    if (ts is Timestamp) {
      parsedTimestamp = ts.toDate();
    }

    // Parse detectedSignals safely.
    final List<String> signals = (data['detectedSignals'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [];

    return SafetyEvent(
      eventId: doc.id,
      userId: data['userId'] as String?,
      eventType: parsedType,
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      riskScore: data['riskScore'] as int? ?? 0,
      riskLevel: data['riskLevel'] as String? ?? 'SAFE',
      detectedSignals: signals,
      timestamp: parsedTimestamp,
    );
  }

  // ---------------------------------------------------------------------------
  // DISPLAY HELPERS
  // ---------------------------------------------------------------------------

  /// Returns a human-readable label for the event type.
  String get eventTypeLabel {
    switch (eventType) {
      case SafetyEventType.safeMonitoring:
        return "Safe Monitoring";
      case SafetyEventType.riskScoreChange:
        return "Risk Score Change";
      case SafetyEventType.unexpectedRoute:
        return "Unexpected Route";
      case SafetyEventType.abnormalMovement:
        return "Abnormal Movement";
      case SafetyEventType.emergencyVoice:
        return "Emergency Voice";
      case SafetyEventType.suspiciousTransport:
        return "Suspicious Transport";
      case SafetyEventType.smartSosWarning:
        return "Smart SOS Warning";
      case SafetyEventType.smartSosPrepare:
        return "Smart SOS Prepare";
      case SafetyEventType.smartSosEmergency:
        return "Smart SOS Emergency";
      case SafetyEventType.manualSosTriggered:
        return "Manual SOS Triggered";
      case SafetyEventType.sosCancelled:
        return "SOS Cancelled";
      case SafetyEventType.emergencyEscapeActivated:
        return "Emergency Escape Activated";
      case SafetyEventType.safeZoneCreated:
        return "Safe Zone Created";
      case SafetyEventType.safeZoneEnter:
        return "Entered Safe Zone";
      case SafetyEventType.safeZoneExit:
        return "Exited Safe Zone";
      case SafetyEventType.safeZoneEnabled:
        return "Safe Zone Enabled";
      case SafetyEventType.safeZoneDisabled:
        return "Safe Zone Disabled";
      case SafetyEventType.locationSharingStarted:
        return "Live Sharing Started";
      case SafetyEventType.locationSharingStopped:
        return "Live Sharing Stopped";
    }
  }
}
