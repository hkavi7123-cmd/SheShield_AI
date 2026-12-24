import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ai_guardian_service.dart';
import 'main.dart';
import 'screens/emergency_confirmation_screen.dart';
import 'services/safety_decision_engine.dart';
import 'services/settings_service.dart';
import 'smart_sos_service.dart';
import 'sos_screen.dart';

/// Coordinates the explicit user-controlled Android Background Guardian.
class BackgroundGuardianService extends ChangeNotifier
    with WidgetsBindingObserver {
  BackgroundGuardianService._();

  static final BackgroundGuardianService instance =
      BackgroundGuardianService._();

  static const MethodChannel _methods = MethodChannel(
    'com.sheshieldai/background_guardian',
  );
  static const EventChannel _events = EventChannel(
    'com.sheshieldai/background_guardian/events',
  );

  StreamSubscription<Object?>? _eventSubscription;
  bool _initialized = false;
  bool _isRunning = false;
  bool _guardianStartedByBackgroundGuardian = false;
  bool _stoppingFromApp = false;
  bool _isEmergencyFlowActive = false;
  bool _pendingImmediateDispatch = false;
  int _lastShakeHandledMs = 0;
  String? _errorMessage;

  bool get isRunning => _isRunning;
  bool get isEmergencyFlowActive => _isEmergencyFlowActive;
  bool get pendingImmediateDispatch => _pendingImmediateDispatch;
  String? get errorMessage => _errorMessage;

  void markEmergencyFlowOpened() {
    _isEmergencyFlowActive = true;
  }

  void markEmergencyFlowClosed() {
    _isEmergencyFlowActive = false;
    _pendingImmediateDispatch = false;
  }

  void consumePendingImmediateDispatch() {
    _pendingImmediateDispatch = false;
  }

  @visibleForTesting
  void resetTestState() {
    _isEmergencyFlowActive = false;
    _pendingImmediateDispatch = false;
    _lastShakeHandledMs = 0;
  }

  void initialize() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    _eventSubscription = _events.receiveBroadcastStream().listen(
      _onNativeEvent,
      onError: (Object error) {
        _errorMessage = 'Could not read Background Guardian service status.';
        notifyListeners();
      },
    );
    unawaited(refreshStatus());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refreshStatus());
    }
  }

  Future<bool> refreshStatus() async {
    try {
      final running = await _methods.invokeMethod<bool>('isRunning') ?? false;
      final wasRunning = _isRunning;
      _setRunning(running);
      if (!running && wasRunning) {
        _errorMessage =
            'Background Guardian stopped unexpectedly. Check permissions '
            'and location services before enabling it again.';
        notifyListeners();
      }
      if (running) {
        final notificationsAllowed = await hasNotificationPermission;
        if (!notificationsAllowed) {
          _errorMessage =
              'Notification permission was revoked. Background Guardian stopped.';
          await _methods.invokeMethod<bool>('stop');
          _setRunning(false);
          notifyListeners();
          return false;
        }
        final locationAllowed = await hasLocationPermission;
        final locationEnabled = await Geolocator.isLocationServiceEnabled();
        if (!locationAllowed || !locationEnabled) {
          _errorMessage = !locationAllowed
              ? 'Location permission is off. Shake SOS remains active, but GPS coordinates may be unavailable.'
              : 'Location services are off. Shake SOS remains active, but GPS coordinates may be unavailable.';
          notifyListeners();
        }
      }
      return running;
    } on PlatformException catch (error) {
      _errorMessage = error.message ?? 'Could not read service status.';
      notifyListeners();
      return false;
    } on MissingPluginException {
      _errorMessage = 'Background Guardian is unavailable on this platform.';
      notifyListeners();
      return false;
    }
  }

  /// Starts only after this method is called by the user's explicit action.
  /// Returns null on success, otherwise a user-presentable failure message.
  Future<String?> start() async {
    _errorMessage = null;

    // Android 13+ hides foreground-service notifications from the drawer when
    // notification permission is denied. Require it for this visible feature.
    var notificationPermission = await Permission.notification.status;
    if (!notificationPermission.isGranted) {
      notificationPermission = await Permission.notification.request();
    }
    if (!notificationPermission.isGranted) {
      return _fail(
        'Allow notifications so Android can clearly show when monitoring '
        'is active.',
      );
    }

    // Request location and SMS permissions if possible so GPS & direct SMS
    // work reliably when screen is locked, without blocking shake detection if GPS is off.
    try {
      var locationPermission = await Geolocator.checkPermission();
      if (locationPermission == LocationPermission.denied) {
        locationPermission = await Geolocator.requestPermission();
      }
      final smsStatus = await Permission.sms.status;
      if (!smsStatus.isGranted && !smsStatus.isPermanentlyDenied) {
        await Permission.sms.request();
      }
    } catch (_) {}

    try {
      await syncNativeConfig();
      final started = await _methods.invokeMethod<bool>('start') ?? false;
      if (!started) {
        return _fail('Android could not start Background Guardian.');
      }

      // startForegroundService() schedules onStartCommand on Android's main
      // thread. Confirm promotion before treating the feature as active.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final confirmedRunning =
          await _methods.invokeMethod<bool>('isRunning') ?? false;
      if (!confirmedRunning) {
        return _fail(
          'Android could not start the foreground service. Check location '
          'and notification permissions, then try again.',
        );
      }

      final guardian = AIGuardianService.instance;
      _guardianStartedByBackgroundGuardian =
          !guardian.snapshot.isProtectionActive;
      if (_guardianStartedByBackgroundGuardian) {
        await guardian.startProtection();
      }
      _setRunning(true);
      return null;
    } on PlatformException catch (error) {
      return _fail(error.message ?? 'Android could not start the service.');
    } on MissingPluginException {
      return _fail('Background Guardian is unavailable on this platform.');
    } catch (error) {
      return _fail('Could not enable monitoring: $error');
    }
  }

  Future<void> stop() async {
    _stoppingFromApp = true;
    try {
      await _methods.invokeMethod<bool>('stop');
      await dismissEmergencyNotification();
    } on PlatformException catch (error) {
      _errorMessage = error.message ?? 'Could not stop Background Guardian.';
    } on MissingPluginException {
      _errorMessage = 'Background Guardian is unavailable on this platform.';
    }
    _setRunning(false);
    _stopGuardianIfOwned();
    _stoppingFromApp = false;
  }

  Future<void> dismissEmergencyNotification() async {
    try {
      await _methods.invokeMethod('dismissEmergencyNotification');
    } catch (e) {
      debugPrint("Could not dismiss emergency notification: $e");
    }
  }

  Future<void> openAppSettings() => Geolocator.openAppSettings();

  Future<bool> get hasLocationPermission async {
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  Future<bool> get hasNotificationPermission async =>
      (await Permission.notification.status).isGranted;

  Future<bool> get hasSmsPermission async =>
      (await Permission.sms.status).isGranted;

  Future<bool> requestSmsPermission() async {
    final status = await Permission.sms.request();
    notifyListeners();
    return status.isGranted;
  }

  Future<bool> canUseFullScreenIntent() async {
    try {
      return await _methods.invokeMethod<bool>('canUseFullScreenIntent') ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> syncNativeConfig() async {
    try {
      final settings = SettingsService.instance;
      await _methods.invokeMethod('updateConfig', {
        'threshold': settings.shakeThreshold,
        'cooldownMs': settings.shakeCooldownMs,
        'resumeOnBoot': settings.resumeProtectionOnBoot,
      });
    } catch (e) {
      debugPrint("Could not sync native BackgroundGuardian config: $e");
    }
  }

  Future<bool> isBatteryOptimizationIgnored() async {
    try {
      return await _methods.invokeMethod<bool>('isBatteryOptimizationIgnored') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestIgnoreBatteryOptimization() async {
    try {
      await _methods.invokeMethod('requestIgnoreBatteryOptimization');
    } catch (e) {
      debugPrint("Could not request battery optimization exemption: $e");
    }
  }

  Future<bool> checkLaunchShakeTrigger() async {
    try {
      final details = await _methods.invokeMapMethod<String, dynamic>(
        'getLaunchShakeDetails',
      );
      if (details != null) {
        final confirmNow = details['confirmNow'] == true;
        final triggered = details['triggered'] == true;
        final magnitude = (details['magnitude'] as num?)?.toDouble() ?? 20.0;
        final timestamp = (details['timestamp'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        if (confirmNow) {
          _handleEmergencyConfirmed(source: 'launch_intent');
          return true;
        }
        if (triggered) {
          await handleShakeEvent(
            magnitude: magnitude,
            timestamp: timestamp,
            source: 'launch_intent_shake',
          );
          return true;
        }
      }
      final triggered =
          await _methods.invokeMethod<bool>('getLaunchShakeTrigger') ?? false;
      if (triggered) {
        await handleShakeEvent(
          magnitude: 25.0,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          source: 'launch_intent_shake',
        );
      }
      return triggered;
    } catch (_) {
      return false;
    }
  }

  void _onNativeEvent(Object? event) {
    if (event is! Map) return;

    final eventType = event['event'];
    if (eventType == 'emergency_confirmed') {
      debugPrint("Background Guardian → NATIVE EMERGENCY CONFIRMED RECEIVED");
      _handleEmergencyConfirmed(source: 'notification_action');
      return;
    }

    if (eventType == 'emergency_cancelled') {
      debugPrint("Background Guardian → NATIVE EMERGENCY CANCELLED RECEIVED");
      _handleEmergencyCancelled();
      return;
    }

    if (eventType == 'shake_detected') {
      final double magnitude = (event['magnitude'] as num?)?.toDouble() ?? 20.0;
      final int timestamp = (event['timestamp'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      debugPrint(
        "Background Guardian → NATIVE SHAKE DETECTED: magnitude=${magnitude.toStringAsFixed(1)} m/s², timestamp=$timestamp",
      );
      unawaited(
        handleShakeEvent(
          magnitude: magnitude,
          timestamp: timestamp,
          source: 'native_background_shake',
        ),
      );
      return;
    }

    if (event['running'] is bool) {
      final running = event['running'] as bool;
      final wasRunning = _isRunning;
      final stoppedByUser = event['stoppedByUser'] == true;
      final nativeError = event['error'];
      if (!running && wasRunning && !stoppedByUser && !_stoppingFromApp) {
        _errorMessage = nativeError is String && nativeError.isNotEmpty
            ? nativeError
            : 'Background Guardian stopped unexpectedly. Check permissions '
                  'and notification settings before enabling it again.';
      }
      _setRunning(running);
      if (!running) _stopGuardianIfOwned();
      if (!running) notifyListeners();
    }
  }

  /// Canonical shake handler shared by native background service and foreground detector.
  ///
  /// 1. Suppresses duplicates within cooldown or active incident.
  /// 2. Submits accelerometer evidence to Dempster-Shafer SafetyDecisionEngine.
  /// 3. Escalates SmartSosService and launches the existing 5-second SosScreen countdown.
  Future<void> handleShakeEvent({
    required double magnitude,
    required int timestamp,
    String source = 'native_background_shake',
  }) async {
    final smartSos = SmartSosService.instance;
    final settings = SettingsService.instance;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (smartSos.isAlertDispatchedForIncident || _isEmergencyFlowActive) {
      debugPrint(
        "Background Guardian → Emergency flow or SOS already active. Suppressing duplicate shake trigger.",
      );
      return;
    }

    if (nowMs - _lastShakeHandledMs < settings.shakeCooldownMs) {
      debugPrint(
        "Background Guardian → Shake within cooldown window. Suppressing duplicate trigger.",
      );
      return;
    }
    _lastShakeHandledMs = nowMs;

    // Integrate accelerometer spike into the Dempster-Shafer safety decision engine
    final dstResult = SafetyDecisionEngine.instance
        .submitAccelerometerShakeEvidence(
      magnitude: magnitude,
      threshold: settings.shakeThreshold,
      timestamp: DateTime.fromMillisecondsSinceEpoch(timestamp),
      sourceId: source,
    );

    AIGuardianService.instance.updateMovementSignal(
      state: MovementSignalState.abnormal,
      intensity: magnitude,
    );

    final bool isForeground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    final String reason = isForeground
        ? "Emergency Shake SOS Detected (${magnitude.toStringAsFixed(1)} m/s² • DST Bel(E): ${(dstResult.beliefEmergency * 100).toStringAsFixed(0)}%)."
        : "Emergency shake detected while app was backgrounded or locked (${magnitude.toStringAsFixed(1)} m/s² • DST Bel(E): ${(dstResult.beliefEmergency * 100).toStringAsFixed(0)}%).";

    // Reserve emergency flow slot before notifying SmartSosService listeners
    // so HomeScreen._onSmartSosEscalation does not push a duplicate screen.
    final bool hasNavigator = appNavigatorKey.currentState != null;
    if (hasNavigator) {
      _isEmergencyFlowActive = true;
    }

    smartSos.escalateToEmergency(
      reason: reason,
      riskScore: 100,
    );

    if (hasNavigator) {
      _openEmergencyWorkflow(
        reason: reason,
        riskScore: 100,
        sendImmediately: false,
      );
    }
    notifyListeners();
  }

  void _handleEmergencyConfirmed({required String source}) {
    final smartSos = SmartSosService.instance;
    if (smartSos.isAlertDispatchedForIncident) {
      return;
    }

    _pendingImmediateDispatch = true;
    final bool shouldOpenWorkflow =
        !_isEmergencyFlowActive && appNavigatorKey.currentState != null;
    if (shouldOpenWorkflow) {
      _isEmergencyFlowActive = true;
    }

    smartSos.escalateToEmergency(
      reason: "Emergency confirmed by user ($source).",
      riskScore: 100,
    );

    if (shouldOpenWorkflow) {
      _openEmergencyWorkflow(
        reason: "Emergency confirmed by user.",
        riskScore: 100,
        sendImmediately: true,
      );
    }
    notifyListeners();
  }

  void _handleEmergencyCancelled() {
    _pendingImmediateDispatch = false;
    _isEmergencyFlowActive = false;
    SmartSosService.instance.reset();
    AIGuardianService.instance.cancelManualSos();
    unawaited(dismissEmergencyNotification());
    final nav = appNavigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
    notifyListeners();
  }

  void _openEmergencyWorkflow({
    required String reason,
    required int riskScore,
    required bool sendImmediately,
  }) {
    final nav = appNavigatorKey.currentState;
    if (nav == null) {
      _isEmergencyFlowActive = false;
      return;
    }

    _isEmergencyFlowActive = true;
    final bool useAutoCountdown = SettingsService.instance.isAutoDispatchEnabled;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final currentNav = appNavigatorKey.currentState;
      if (currentNav == null) {
        _isEmergencyFlowActive = false;
        return;
      }

      final Widget targetScreen = (sendImmediately || useAutoCountdown)
          ? SosScreen(
              triggeredByShake: !sendImmediately,
              sendImmediately: sendImmediately,
            )
          : EmergencyConfirmationScreen(
              triggerReason: reason,
              riskScore: riskScore,
              detectionSource: 'Shake Protection',
            );

      currentNav.push(
        MaterialPageRoute(builder: (_) => targetScreen),
      ).then((_) {
        _isEmergencyFlowActive = false;
        _pendingImmediateDispatch = false;
      });
    });
  }

  void _setRunning(bool value) {
    if (_isRunning == value) return;
    _isRunning = value;
    if (!value) _stopGuardianIfOwned();
    notifyListeners();
  }

  void _stopGuardianIfOwned() {
    if (!_guardianStartedByBackgroundGuardian) return;
    _guardianStartedByBackgroundGuardian = false;
    AIGuardianService.instance.stopProtection();
  }

  String _fail(String message) {
    _errorMessage = message;
    notifyListeners();
    return message;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_eventSubscription?.cancel());
    super.dispose();
  }
}
