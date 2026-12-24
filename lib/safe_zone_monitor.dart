import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'safe_zone_service.dart';
import 'ai_guardian_service.dart';
import 'ai_risk_engine.dart';
import 'safety_history_service.dart';
import 'safety_event_model.dart';
import 'location_stream_coordinator.dart';

/// The current safe zone state for monitoring purposes.
enum SafeZoneState {
  /// User is inside at least one enabled safe zone.
  inside,

  /// User is outside all enabled safe zones.
  outside,

  /// Monitoring has not yet determined the state (initial / calibrating).
  unknown,
}

/// Snapshot representing the current safe zone monitoring status.
class SafeZoneSnapshot {
  final SafeZoneState state;
  final String? activeZoneName;
  final double? distanceFromNearest;
  final DateTime lastUpdated;

  const SafeZoneSnapshot({
    required this.state,
    this.activeZoneName,
    this.distanceFromNearest,
    required this.lastUpdated,
  });

  factory SafeZoneSnapshot.initial() {
    return SafeZoneSnapshot(
      state: SafeZoneState.unknown,
      activeZoneName: null,
      distanceFromNearest: null,
      lastUpdated: DateTime.now(),
    );
  }
}

/// Monitors the user's GPS location against configured Safe Zones.
///
/// Uses the existing [Geolocator] package for GPS positioning and
/// integrates with:
/// - [AIGuardianService] for safety signal updates
/// - [SafetyHistoryService] for timeline event recording
///
/// Implements hysteresis/debounce to prevent GPS boundary flickering
/// from generating repeated enter/exit events.
class SafeZoneMonitor extends ChangeNotifier {
  // ---------------------------------------------------------------------------
  // SINGLETON
  // ---------------------------------------------------------------------------

  static final SafeZoneMonitor instance = SafeZoneMonitor._internal();

  SafeZoneMonitor._internal();

  // ---------------------------------------------------------------------------
  // CONFIGURATION
  // ---------------------------------------------------------------------------

  /// Number of consecutive outside readings required before declaring exit.
  /// This prevents GPS jitter from triggering false exits.
  static const int _exitConsecutiveThreshold = 3;

  /// Number of consecutive inside readings required before declaring entry.
  static const int _entryConsecutiveThreshold = 2;

  /// Minimum interval between location checks (in seconds).
  static const int _minCheckIntervalSeconds = 10;

  /// Minimum interval between duplicate timeline events of the same type.
  static const int _eventCooldownSeconds = 120;

  // ---------------------------------------------------------------------------
  // STATE
  // ---------------------------------------------------------------------------

  SafeZoneSnapshot _snapshot = SafeZoneSnapshot.initial();

  SafeZoneSnapshot get snapshot => _snapshot;

  bool _isMonitoring = false;

  bool get isMonitoring => _isMonitoring;

  StreamSubscription<Position>? _positionSubscription;

  Position? _lastPositionEvaluatedBySharedStream;

  /// Counter for consecutive "outside" readings (for hysteresis).
  int _consecutiveOutsideCount = 0;

  /// Counter for consecutive "inside" readings (for hysteresis).
  int _consecutiveInsideCount = 0;

  /// Last confirmed safe zone state (after hysteresis).
  SafeZoneState _confirmedState = SafeZoneState.unknown;

  /// Timestamp of last location evaluation to enforce minimum interval.
  DateTime _lastEvaluationTime = DateTime.fromMillisecondsSinceEpoch(0);

  /// Timestamps for timeline event cooldown.
  final Map<SafetyEventType, DateTime> _lastEventTimes = {};

  // ---------------------------------------------------------------------------
  // START MONITORING
  // ---------------------------------------------------------------------------

  /// Starts GPS-based safe zone monitoring.
  ///
  /// Uses the existing [Geolocator] package. Does NOT request new
  /// permissions — relies on permissions already granted by the project.
  Future<void> startMonitoring() async {
    if (_isMonitoring) return;

    if (!await Geolocator.isLocationServiceEnabled()) {
      debugPrint('SafeZoneMonitor → Location service is disabled.');
      return;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      debugPrint('SafeZoneMonitor → Location permission unavailable.');
      return;
    }

    _isMonitoring = true;
    _lastPositionEvaluatedBySharedStream = null;
    _consecutiveOutsideCount = 0;
    _consecutiveInsideCount = 0;
    _confirmedState = SafeZoneState.unknown;

    _positionSubscription?.cancel();
    final locationFeed = LocationStreamCoordinator.instance;
    _positionSubscription = locationFeed.positions.listen(
      _onSharedPositionUpdate,
      onError: (e) {
        debugPrint('SafeZoneMonitor → GPS error: $e');
      },
    );
    locationFeed.acquire(LocationStreamCoordinator.safeZoneOwner);

    // A stream may wait for movement before its first callback. Seed the
    // state immediately so the Home card is useful without moving first.
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      _lastPositionEvaluatedBySharedStream = position;
      _onPositionUpdate(position);
    } catch (e) {
      debugPrint('SafeZoneMonitor → Initial GPS fix unavailable: $e');
    }

    notifyListeners();

    debugPrint('SafeZoneMonitor → Monitoring started.');
  }

  // ---------------------------------------------------------------------------
  // STOP MONITORING
  // ---------------------------------------------------------------------------

  /// Stops GPS-based safe zone monitoring.
  void stopMonitoring() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _lastPositionEvaluatedBySharedStream = null;
    unawaited(
      LocationStreamCoordinator.instance.release(
        LocationStreamCoordinator.safeZoneOwner,
      ),
    );

    _isMonitoring = false;
    _consecutiveOutsideCount = 0;
    _consecutiveInsideCount = 0;

    _snapshot = SafeZoneSnapshot.initial();

    notifyListeners();

    debugPrint('SafeZoneMonitor → Monitoring stopped.');
  }

  // ---------------------------------------------------------------------------
  // POSITION UPDATE HANDLER
  // ---------------------------------------------------------------------------

  void _onSharedPositionUpdate(Position position) {
    final previous = _lastPositionEvaluatedBySharedStream;
    if (previous != null &&
        Geolocator.distanceBetween(
              previous.latitude,
              previous.longitude,
              position.latitude,
              position.longitude,
            ) <
            20) {
      return;
    }

    _lastPositionEvaluatedBySharedStream = position;
    _onPositionUpdate(position);
  }

  void _onPositionUpdate(Position position) {
    final now = DateTime.now();

    if (now.difference(_lastEvaluationTime).inSeconds <
        _minCheckIntervalSeconds) {
      return;
    }

    _lastEvaluationTime = now;

    final enabledZones = SafeZoneService.instance.enabledZones;

    if (enabledZones.isEmpty) {
      _consecutiveInsideCount = 0;
      _consecutiveOutsideCount = 0;
      _confirmedState = SafeZoneState.unknown;
      if (AIGuardianService.instance.snapshot.safeZoneExit) {
        AIGuardianService.instance.updateSafeZoneSignal(
          hasExitedSafeZone: false,
        );
      }
      if (_snapshot.state != SafeZoneState.unknown) {
        _snapshot = SafeZoneSnapshot(
          state: SafeZoneState.unknown,
          lastUpdated: now,
        );

        notifyListeners();
      }

      return;
    }

    String? insideZoneName;
    double nearestDistance = double.infinity;

    for (final zone in enabledZones) {
      final distance = _calculateDistanceMeters(
        position.latitude,
        position.longitude,
        zone.latitude,
        zone.longitude,
      );

      if (distance < nearestDistance) {
        nearestDistance = distance;
      }

      if (distance <= zone.radiusInMeters) {
        insideZoneName = zone.name;
        break;
      }
    }

    final bool isInsideAny = insideZoneName != null;

    // -------------------------------------------------------------------------
    // HYSTERESIS / DEBOUNCE
    // -------------------------------------------------------------------------

    if (isInsideAny) {
      _consecutiveInsideCount++;
      _consecutiveOutsideCount = 0;
    } else {
      _consecutiveOutsideCount++;
      _consecutiveInsideCount = 0;
    }

    SafeZoneState newConfirmedState = _confirmedState;

    if (isInsideAny && _consecutiveInsideCount >= _entryConsecutiveThreshold) {
      newConfirmedState = SafeZoneState.inside;
    } else if (!isInsideAny &&
        _consecutiveOutsideCount >= _exitConsecutiveThreshold) {
      newConfirmedState = SafeZoneState.outside;
    }

    // -------------------------------------------------------------------------
    // STATE TRANSITION EVENTS
    // -------------------------------------------------------------------------

    if (newConfirmedState != _confirmedState) {
      final previousState = _confirmedState;
      _confirmedState = newConfirmedState;

      if (previousState != SafeZoneState.unknown) {
        if (newConfirmedState == SafeZoneState.outside) {
          _onSafeZoneExit(nearestDistance);
        } else if (newConfirmedState == SafeZoneState.inside) {
          _onSafeZoneEnter(insideZoneName ?? 'Safe Zone');
        }
      }
    }

    // Update snapshot.
    _snapshot = SafeZoneSnapshot(
      state: _confirmedState,
      activeZoneName: isInsideAny ? insideZoneName : null,
      distanceFromNearest: nearestDistance,
      lastUpdated: now,
    );

    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // SAFE ZONE EXIT HANDLER
  // ---------------------------------------------------------------------------

  void _onSafeZoneExit(double distance) {
    debugPrint(
      'SafeZoneMonitor → SAFE ZONE EXIT detected '
      '(distance: ${distance.toStringAsFixed(0)}m)',
    );

    _recordTimelineEvent(
      eventType: SafetyEventType.safeZoneExit,
      title: 'Exited Safe Zone',
      description:
          'You have left your safe zone. '
          'SheShield AI is monitoring your safety.',
    );

    // Safe Zone exit is only a safety signal.
    // It does NOT automatically trigger emergency SOS.
    _feedAIGuardianSignal(hasExitedSafeZone: true);
  }

  // ---------------------------------------------------------------------------
  // SAFE ZONE ENTER HANDLER
  // ---------------------------------------------------------------------------

  void _onSafeZoneEnter(String zoneName) {
    debugPrint(
      'SafeZoneMonitor → SAFE ZONE ENTER detected '
      '(zone: "$zoneName")',
    );

    _recordTimelineEvent(
      eventType: SafetyEventType.safeZoneEnter,
      title: 'Entered Safe Zone',
      description: 'You are now inside your safe zone "$zoneName".',
    );

    _feedAIGuardianSignal(hasExitedSafeZone: false);
  }

  // ---------------------------------------------------------------------------
  // TIMELINE RECORDING
  // ---------------------------------------------------------------------------

  void _recordTimelineEvent({
    required SafetyEventType eventType,
    required String title,
    required String description,
  }) {
    final now = DateTime.now();
    final lastTime = _lastEventTimes[eventType];

    if (lastTime != null &&
        now.difference(lastTime).inSeconds < _eventCooldownSeconds) {
      debugPrint(
        'SafeZoneMonitor → Suppressed duplicate event: '
        '${eventType.name} '
        '(within ${_eventCooldownSeconds}s cooldown)',
      );
      return;
    }

    _lastEventTimes[eventType] = now;

    final riskResult = AIRiskEngine.instance.result;

    SafetyHistoryService.instance.addEvent(
      eventType: eventType,
      title: title,
      description: description,
      riskScore: riskResult.score,
      riskLevel: riskResult.title,
    );
  }

  // ---------------------------------------------------------------------------
  // AI GUARDIAN INTEGRATION
  // ---------------------------------------------------------------------------

  /// Feeds the Safe Zone Exit as an additional safety signal to the
  /// AI Guardian's risk engine.
  ///
  /// This does NOT trigger an emergency. It adds safeZoneExit as a
  /// signal so the AI Risk Engine can factor it into the overall score.
  void _feedAIGuardianSignal({required bool hasExitedSafeZone}) {
    final guardian = AIGuardianService.instance;

    if (!guardian.snapshot.isProtectionActive) {
      debugPrint(
        'SafeZoneMonitor → AI Guardian inactive; retaining Safe Zone signal '
        'for the next protection session.',
      );
    }
    guardian.updateSafeZoneSignal(hasExitedSafeZone: hasExitedSafeZone);
  }

  // ---------------------------------------------------------------------------
  // DISTANCE CALCULATION
  // ---------------------------------------------------------------------------

  /// Calculates the distance in meters between two GPS coordinates
  /// using the Haversine formula.
  static double _calculateDistanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371000;

    final double dLat = _degToRad(lat2 - lat1);

    final double dLon = _degToRad(lon2 - lon1);

    final double a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_degToRad(lat1)) *
            cos(_degToRad(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadius * c;
  }

  static double _degToRad(double deg) {
    return deg * (pi / 180);
  }

  // ---------------------------------------------------------------------------
  // DISPOSE
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    super.dispose();
  }
}
