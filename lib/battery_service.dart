import 'dart:async';
import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum BatteryMode {
  normal('Normal', '100% – 31%'),
  batterySaving('Battery Saving', '30% – 21%'),
  critical('Critical Battery', '20% – 11%'),
  emergency('Emergency Battery', '10% – 0%');

  final String label;
  final String range;

  const BatteryMode(this.label, this.range);
}

/// Central coordinator for monitoring device battery state and managing
/// Battery-Aware Safety Mode optimizations.
///
/// Operates 100% locally and offline without sending telemetry to remote services.
class BatteryService extends ChangeNotifier {
  BatteryService._internal();

  static final BatteryService instance = BatteryService._internal();

  static const String _prefKeyEnabled = 'battery_aware_mode_enabled';

  final Battery _battery = Battery();
  StreamSubscription<BatteryState>? _stateSubscription;

  bool _initialized = false;
  bool _isEnabled = true;
  int _batteryLevel = 100;
  BatteryState _batteryState = BatteryState.unknown;

  bool get initialized => _initialized;
  bool get isEnabled => _isEnabled;
  int get batteryLevel => _batteryLevel;
  BatteryState get batteryState => _batteryState;
  bool get isCharging =>
      _batteryState == BatteryState.charging ||
      _batteryState == BatteryState.full;

  BatteryMode get currentMode {
    if (_batteryLevel <= 10) return BatteryMode.emergency;
    if (_batteryLevel <= 20) return BatteryMode.critical;
    if (_batteryLevel <= 30) return BatteryMode.batterySaving;
    return BatteryMode.normal;
  }

  /// Active optimization description for display in UI.
  String get activeOptimizationText {
    if (!_isEnabled) return 'Disabled by user. High precision safety default active.';
    if (isCharging) return 'Device charging. Full safety performance active.';
    switch (currentMode) {
      case BatteryMode.normal:
        return 'Standard location sensitivity & background activity.';
      case BatteryMode.batterySaving:
        return 'Non-critical background activity reduced. Location filter adjusted to 15m.';
      case BatteryMode.critical:
        return 'Location filter set to 25m balanced. Emergency SOS & AI Guardian active.';
      case BatteryMode.emergency:
        return 'Location filter set to 50m. All non-essential sync paused. Emergency SOS prioritized.';
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      _isEnabled = prefs.getBool(_prefKeyEnabled) ?? true;
    } catch (e) {
      debugPrint('BatteryService → Prefs read error: $e');
    }

    try {
      _batteryLevel = await _battery.batteryLevel;
      _batteryState = await _battery.batteryState;
    } catch (e) {
      debugPrint('BatteryService → Initial battery query error: $e');
    }

    // Passive broadcast listener (OS events)
    _stateSubscription = _battery.onBatteryStateChanged.listen(
      (state) async {
        _batteryState = state;
        await _refreshLevel();
      },
      onError: (e) {
        debugPrint('BatteryService → Battery state stream error: $e');
      },
    );

    notifyListeners();
  }

  Future<void> _refreshLevel() async {
    try {
      final level = await _battery.batteryLevel;
      if (level != _batteryLevel) {
        _batteryLevel = level;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('BatteryService → Level refresh error: $e');
    }
  }

  /// Manually trigger a level check (useful after ADB state changes in testing).
  Future<void> checkBatteryStatus() async {
    try {
      _batteryLevel = await _battery.batteryLevel;
      _batteryState = await _battery.batteryState;
      notifyListeners();
    } catch (e) {
      debugPrint('BatteryService → Check status error: $e');
    }
  }

  Future<void> setBatteryAwareEnabled(bool enabled) async {
    if (_isEnabled == enabled) return;
    _isEnabled = enabled;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKeyEnabled, enabled);
    } catch (e) {
      debugPrint('BatteryService → Prefs write error: $e');
    }
  }

  @override
  void dispose() {
    _stateSubscription?.cancel();
    super.dispose();
  }
}
