import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/settings_service.dart';
import '../smart_sos_service.dart';
import '../safety_history_service.dart';
import '../safety_event_model.dart';
import '../background_guardian_service.dart';
import '../sos_screen.dart';

/// Dedicated emergency confirmation and countdown screen.
///
/// Gives the user a clear opportunity to cancel false alarms (e.g. dropped phone,
/// accidental shake, or false acoustic keyword) while providing immediate one-tap
/// SOS confirmation or auto-dispatch for incapacitated users.
class EmergencyConfirmationScreen extends StatefulWidget {
  final String triggerReason;
  final int riskScore;
  final String? detectionSource;

  const EmergencyConfirmationScreen({
    super.key,
    required this.triggerReason,
    this.riskScore = 100,
    this.detectionSource,
  });

  @override
  State<EmergencyConfirmationScreen> createState() =>
      _EmergencyConfirmationScreenState();
}

class _EmergencyConfirmationScreenState
    extends State<EmergencyConfirmationScreen>
    with SingleTickerProviderStateMixin {
  late int _remainingSeconds;
  Timer? _countdownTimer;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  bool _isDispatched = false;

  final SettingsService _settings = SettingsService.instance;

  @override
  void initState() {
    super.initState();
    BackgroundGuardianService.instance.markEmergencyFlowOpened();
    _remainingSeconds = _settings.emergencyCountdownSeconds;

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Initial warning vibration
    HapticFeedback.heavyImpact();

    _startCountdown();
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_remainingSeconds > 1) {
        setState(() {
          _remainingSeconds--;
        });
        if (_settings.vibration) {
          HapticFeedback.mediumImpact();
        }
      } else {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
        });

        if (_settings.isAutoDispatchEnabled && !_isDispatched) {
          _confirmAndDispatchSOS(autoTriggered: true);
        }
      }
    });
  }

  Future<void> _confirmAndDispatchSOS({bool autoTriggered = false}) async {
    if (_isDispatched) return;
    _isDispatched = true;
    _countdownTimer?.cancel();

    // Dismiss native lock-screen notification
    await BackgroundGuardianService.instance.dismissEmergencyNotification();

    if (!mounted) return;

    // Navigate directly into canonical SOS Screen which dispatches immediately
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => const SosScreen(sendImmediately: true),
      ),
    );
  }

  Future<void> _cancelEmergency() async {
    _countdownTimer?.cancel();

    // Dismiss native lock-screen notification
    await BackgroundGuardianService.instance.dismissEmergencyNotification();

    // Reset Smart SOS incident state so subsequent events can trigger normally
    SmartSosService.instance.reset();

    // Log cancellation into safety history
    unawaited(SafetyHistoryService.instance.addEvent(
      eventType: SafetyEventType.sosCancelled,
      title: 'Emergency Alarm Cancelled',
      description:
          'Possible emergency alarm (${widget.triggerReason}) was safely cancelled by user.',
      riskScore: widget.riskScore,
      riskLevel: 'RESOLVED',
    ));

    HapticFeedback.lightImpact();

    if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pulseController.dispose();
    BackgroundGuardianService.instance.markEmergencyFlowClosed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isAuto = _settings.isAutoDispatchEnabled;

    return PopScope(
      canPop: false, // Prevent accidental back gestures during emergency
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _cancelEmergency();
        }
      },
      child: Scaffold(
        backgroundColor: dark ? const Color(0xFF140D1D) : const Color(0xFFFFF1F2),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top Header Badge
                Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.red.shade400),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            "POSSIBLE EMERGENCY DETECTED",
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.triggerReason,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: dark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isAuto
                          ? "SOS alerts will be sent automatically when timer expires unless you cancel."
                          : "Manual confirmation required. Tap Send SOS Now to alert emergency contacts.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),

                // Center Pulsing Countdown Dial
                ScaleTransition(
                  scale: _pulseAnimation,
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red.shade600,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.4),
                          blurRadius: 36,
                          spreadRadius: 8,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            "$_remainingSeconds",
                            style: const TextStyle(
                              fontSize: 72,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isAuto ? "SECONDS TO SOS" : "AWAITING CONFIRMATION",
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.white70,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Bottom Action Buttons
                Column(
                  children: [
                    // Primary Action: SEND SOS NOW
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 6,
                        ),
                        onPressed: () => _confirmAndDispatchSOS(autoTriggered: false),
                        icon: const Icon(Icons.emergency_rounded, size: 28),
                        label: const Text(
                          "🚨 SEND SOS NOW",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Secondary Action: CANCEL FALSE ALARM
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: dark ? Colors.grey.shade600 : Colors.grey.shade400,
                            width: 1.5,
                          ),
                          foregroundColor: dark ? Colors.white : Colors.black87,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _cancelEmergency,
                        icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.green),
                        label: const Text(
                          "✅ I'M SAFE — CANCEL ALARM",
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
