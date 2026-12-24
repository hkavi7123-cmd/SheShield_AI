import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'smart_sos_service.dart';

/// Service to detect high-level shaking of the device.
class ShakeDetectorService {
  final VoidCallback onShake;
  final void Function(double magnitude)? onShakeDetected;

  /// Threshold for high-level shaking (m/s^2).
  /// Normal walking/gentle movement is 0-5.
  /// High-level shaking spikes over 20-25 m/s^2.
  final double shakeThreshold;

  /// Minimum time between shake triggers (in ms) to prevent duplicate events.
  final int shakeCooldownMs;

  /// Minimum number of high acceleration spikes required within [spikeWindowMs].
  final int minSpikes;
  final int spikeWindowMs;

  /// Minimum separation between consecutive counted spikes (in ms) to reject
  /// adjacent samples from a single impact/drop.
  final int minSpikeIntervalMs;

  StreamSubscription? _streamSubscription;
  int _lastShakeTimestamp = 0;
  int _lastCountedSpikeTimestamp = 0;
  bool _sawValleySinceLastSpike = true;
  final List<int> _spikeTimestamps = [];

  bool get isListening => _streamSubscription != null;

  ShakeDetectorService({
    required this.onShake,
    this.onShakeDetected,
    this.shakeThreshold = 20.0,
    this.shakeCooldownMs = 3500,
    this.minSpikes = 2,
    this.spikeWindowMs = 1200,
    this.minSpikeIntervalMs = 140,
  });

  /// Starts listening to phone accelerometer motion.
  void startListening() {
    stopListening();

    try {
      _streamSubscription = userAccelerometerEventStream().listen(
        (UserAccelerometerEvent event) {
          processAccelerationSample(event.x, event.y, event.z);
        },
        onError: (error) {
          // Fallback to standard accelerometer stream if userAccelerometer fails
          _streamSubscription = accelerometerEventStream().listen(
            (AccelerometerEvent event) {
              // Accelerometer includes 9.80665 m/s^2 gravity, calculate net magnitude
              final double magnitude =
                  sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
              final double netMagnitude = (magnitude - 9.80665).abs();
              processNetAcceleration(netMagnitude);
            },
          );
        },
      );
    } catch (e) {
      if (kDebugMode) {
        print("Error starting shake sensor: $e");
      }
    }
  }

  /// Processes a linear (gravity-free) 3-axis acceleration sample.
  void processAccelerationSample(
    double x,
    double y,
    double z, {
    int? timestampMs,
  }) {
    final double netAcceleration = sqrt(x * x + y * y + z * z);
    processNetAcceleration(netAcceleration, timestampMs: timestampMs);
  }

  /// Processes a precomputed net acceleration magnitude (m/s^2, gravity removed).
  void processNetAcceleration(
    double netAcceleration, {
    int? timestampMs,
  }) {
    // If an alert was already dispatched for the current incident, suppress repeated triggers
    if (SmartSosService.instance.isAlertDispatchedForIncident) {
      return;
    }

    final int now = timestampMs ?? DateTime.now().millisecondsSinceEpoch;

    // Check if in cooldown period
    if (_lastShakeTimestamp > 0 && now - _lastShakeTimestamp < shakeCooldownMs) {
      return;
    }

    // Track valley between shake oscillations to avoid single-impact false positives
    if (netAcceleration < shakeThreshold * 0.65) {
      _sawValleySinceLastSpike = true;
      return;
    }

    if (netAcceleration >= shakeThreshold) {
      final int elapsedSinceLastSpike = now - _lastCountedSpikeTimestamp;
      if (elapsedSinceLastSpike < minSpikeIntervalMs) {
        return;
      }
      if (!_sawValleySinceLastSpike && elapsedSinceLastSpike < 240) {
        return;
      }

      _lastCountedSpikeTimestamp = now;
      _sawValleySinceLastSpike = false;
      _spikeTimestamps.add(now);

      // Remove spikes outside window
      _spikeTimestamps.removeWhere((ts) => now - ts > spikeWindowMs);

      if (_spikeTimestamps.length >= minSpikes) {
        _lastShakeTimestamp = now;
        _spikeTimestamps.clear();
        _sawValleySinceLastSpike = true;
        onShakeDetected?.call(netAcceleration);
        onShake();
      }
    }
  }

  /// Stops listening to accelerometer events.
  void stopListening() {
    _streamSubscription?.cancel();
    _streamSubscription = null;
    _spikeTimestamps.clear();
    _lastCountedSpikeTimestamp = 0;
    _sawValleySinceLastSpike = true;
  }
}
