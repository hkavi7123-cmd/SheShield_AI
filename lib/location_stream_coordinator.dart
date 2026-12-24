import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'battery_service.dart';

/// Shares one GPS subscription between AI Guardian and Safe Zone monitoring.
///
/// Supports adaptive battery optimization via [BatteryService] and immediate SOS override precision.
/// Live Location Sharing keeps its own explicitly consented session stream.
class LocationStreamCoordinator {
  LocationStreamCoordinator._() {
    BatteryService.instance.addListener(_onBatteryStateChanged);
  }

  static final LocationStreamCoordinator instance =
      LocationStreamCoordinator._();

  static const String aiGuardianOwner = 'ai_guardian';
  static const String safeZoneOwner = 'safe_zone';

  final StreamController<Position> _positions =
      StreamController<Position>.broadcast();
  final Set<String> _owners = <String>{};
  StreamSubscription<Position>? _sourceSubscription;

  bool _isSosActive = false;
  LocationSettings _currentSettings = const LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 5,
  );

  Stream<Position> get positions => _positions.stream;
  bool get isSosActive => _isSosActive;

  /// Sets SOS active state. Overrides battery optimization immediately to maximum precision.
  void setSosActive(bool active) {
    if (_isSosActive == active) return;
    _isSosActive = active;
    _reevaluateSettings();
  }

  void _onBatteryStateChanged() {
    _reevaluateSettings();
  }

  LocationSettings _computeTargetSettings() {
    if (_isSosActive) {
      // SOS Precision override: High accuracy, immediate updates (0m distance filter)
      return const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
      );
    }

    final battery = BatteryService.instance;
    if (!battery.isEnabled || battery.isCharging) {
      return const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      );
    }

    switch (battery.currentMode) {
      case BatteryMode.normal:
        return const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        );
      case BatteryMode.batterySaving:
        return const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
        );
      case BatteryMode.critical:
        return const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 25,
        );
      case BatteryMode.emergency:
        return const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 50,
        );
    }
  }

  void _reevaluateSettings() {
    final target = _computeTargetSettings();
    if (_currentSettings.accuracy == target.accuracy &&
        _currentSettings.distanceFilter == target.distanceFilter) {
      return;
    }
    _currentSettings = target;
    if (_owners.isNotEmpty) {
      _startStream();
    }
  }

  void acquire(String owner) {
    if (!_owners.add(owner) || _owners.length != 1) return;
    _startStream();
  }

  void _startStream() {
    try {
      _sourceSubscription?.cancel();
      _sourceSubscription = Geolocator.getPositionStream(
        locationSettings: _currentSettings,
      ).listen(_positions.add, onError: _positions.addError);
    } catch (error, stackTrace) {
      _positions.addError(error, stackTrace);
    }
  }

  Future<void> release(String owner) async {
    if (!_owners.remove(owner) || _owners.isNotEmpty) return;

    final source = _sourceSubscription;
    _sourceSubscription = null;
    await source?.cancel();
  }

  @visibleForTesting
  int get activeOwnerCount => _owners.length;
}
