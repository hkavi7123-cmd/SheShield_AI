import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'emergency_contact.dart';
import 'nearby_help_screen.dart';
import 'nearby_help_service.dart';
import 'ai_guardian_service.dart';
import 'background_guardian_service.dart';
import 'smart_sos_service.dart';
import 'location_stream_coordinator.dart';
import 'services/settings_service.dart';
import 'screens/emergency_escape_screen.dart';
import 'safety_history_service.dart';
import 'connectivity_service.dart';
import 'safety_event_model.dart';
import 'ai_risk_engine.dart';

class SosScreen extends StatefulWidget {
  final bool triggeredByShake;
  final bool sendImmediately;

  const SosScreen({
    super.key,
    this.triggeredByShake = false,
    this.sendImmediately = false,
  });

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  // -------------------------------------------------------------------------
  // EXISTING SOS STATE (PRESERVED)
  // -------------------------------------------------------------------------

  late int countdown;
  Timer? timer;
  bool isSending = false;
  bool isSent = false;
  String statusMessage = "SOS will activate automatically";
  bool _navigatedToEscapeMode = false;
  Position? _capturedPosition;
  String _capturedAddress = "";

  // -------------------------------------------------------------------------
  // SMART SOS STATE
  // -------------------------------------------------------------------------

  /// Latest Smart SOS result snapshot used for UI rendering.
  SmartSosResult _smartSosResult = SmartSosService.instance.result;

  /// Guard flag to prevent duplicate Smart SOS escalation triggers.
  /// Once the existing sendSOS() is invoked via Smart SOS escalation,
  /// this becomes true and further escalation callbacks are ignored.
  bool _smartSosEscalated = false;
  bool _alertDispatched = false;
  bool _locationUnavailable = false;
  bool _locationPermissionDenied = false;

  // -------------------------------------------------------------------------
  // DESIGN CONSTANTS (SheShield AI palette)
  // -------------------------------------------------------------------------

  static const Color _purple = Color(0xFF6C3EF4);
  static const Color _emergencyRed = Color(0xFFFF3B30);
  static const Color _safeGreen = Color(0xFF34C759);
  static const Color _warningAmber = Color(0xFFFF9500);
  static const Color _prepareOrange = Color(0xFFFF6B00);

  // -------------------------------------------------------------------------
  // LIFECYCLE
  // -------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();

    BackgroundGuardianService.instance.markEmergencyFlowOpened();
    BackgroundGuardianService.instance.addListener(_onBackgroundGuardianUpdate);

    if (widget.sendImmediately) {
      countdown = 0;
      statusMessage = "Emergency confirmed! Dispatching SOS alerts...";
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) sendSOS();
      });
    } else {
      countdown = SettingsService.instance.sosCountdown;
      startCountdown();
    }

    // Listen to Smart SOS changes from the AI Guardian decision pipeline.
    SmartSosService.instance.addListener(_onSmartSosChanged);
  }

  @override
  void dispose() {
    timer?.cancel();
    SmartSosService.instance.removeListener(_onSmartSosChanged);
    BackgroundGuardianService.instance.removeListener(_onBackgroundGuardianUpdate);
    BackgroundGuardianService.instance.markEmergencyFlowClosed();
    LocationStreamCoordinator.instance.setSosActive(false);
    super.dispose();
  }

  void _onBackgroundGuardianUpdate() {
    if (!mounted) return;
    final bg = BackgroundGuardianService.instance;
    if (bg.pendingImmediateDispatch && !isSending && !isSent && !_alertDispatched) {
      bg.consumePendingImmediateDispatch();
      timer?.cancel();
      sendSOS();
    }
  }

  // -------------------------------------------------------------------------
  // SMART SOS LISTENER
  // -------------------------------------------------------------------------

  /// Called whenever SmartSosService notifies listeners.
  ///
  /// Updates the local snapshot for UI and checks whether an automatic
  /// escalation to the existing SOS flow should occur.
  ///
  /// SAFETY RULES:
  /// - Only escalate when shouldEscalate == true (i.e. EMERGENCY level).
  /// - Only escalate once (_smartSosEscalated guard).
  /// - Never escalate if an SOS is already in progress (isSending/isSent).
  /// - Uses post-frame callback to avoid setState-during-build.
  void _onSmartSosChanged() {
    if (!mounted) return;

    final latestResult = SmartSosService.instance.result;

    // Schedule UI update safely after the current frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      setState(() {
        _smartSosResult = latestResult;
      });

      // Check for automatic escalation.
      // When SosScreen was opened by shake detection, preserve the 5-second
      // countdown so the user has time to cancel false alarms.
      if (!widget.triggeredByShake &&
          latestResult.shouldEscalate &&
          !_smartSosEscalated &&
          !isSending &&
          !isSent) {
        _smartSosEscalated = true;

        // Cancel the manual countdown — Smart SOS is taking over.
        timer?.cancel();

        debugPrint(
          "Smart SOS → EMERGENCY escalation triggered "
          "(Risk Score: ${latestResult.riskScore})",
        );

        // Trigger the existing SOS flow.
        sendSOS();
      }
    });
  }

  // -------------------------------------------------------------------------
  // EXISTING SOS LOGIC (FULLY PRESERVED)
  // -------------------------------------------------------------------------

  Future<void> sendSOS() async {
    if (isSending || _alertDispatched || SmartSosService.instance.isAlertDispatchedForIncident) {
      return;
    }
    _alertDispatched = true;
    SmartSosService.instance.markAlertDispatched();
    unawaited(BackgroundGuardianService.instance.dismissEmergencyNotification());

    timer?.cancel();
    LocationStreamCoordinator.instance.setSosActive(true);

    // Broadcast Manual SOS to AI Guardian
    AIGuardianService.instance.triggerManualSos(
      reason: widget.triggeredByShake
          ? "Shake SOS countdown completed."
          : "Manual SOS triggered from SOS screen.",
    );

    setState(() {
      isSending = true;
      statusMessage = "Accessing GPS location and preparing emergency alerts...";
    });

    final prefs = await SharedPreferences.getInstance();
    List<String> rawContacts = prefs.getStringList("contacts") ?? [];

    // Check SMS and Location permissions safely without blocking background/lockscreen dispatch
    PermissionStatus smsPermission = PermissionStatus.denied;
    PermissionStatus locationPermission = PermissionStatus.denied;
    try {
      smsPermission = await Permission.sms.status;
      locationPermission = await Permission.location.status;
      final isForeground =
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      if (isForeground) {
        final toRequest = <Permission>[
          if (!smsPermission.isGranted) Permission.sms,
          if (!locationPermission.isGranted) Permission.location,
        ];
        if (toRequest.isNotEmpty) {
          final permissions = await toRequest.request();
          smsPermission = permissions[Permission.sms] ?? smsPermission;
          locationPermission =
              permissions[Permission.location] ?? locationPermission;
        }
      }
      _locationPermissionDenied = !locationPermission.isGranted;
    } catch (_) {}

    // Get current location
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (e) {
      try {
        position = await Geolocator.getLastKnownPosition()
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    _locationUnavailable = position == null;

    String address = "";
    if (position != null) {
      _capturedPosition = position;
      address = await NearbyHelpService.getAddressFromCoordinates(position.latitude, position.longitude);
      _capturedAddress = address;
    }

    if (rawContacts.isEmpty) {
      unawaited(SafetyHistoryService.instance.addEvent(
        eventType: SafetyEventType.smartSosEmergency,
        title: 'Emergency SOS Triggered - No Contacts',
        description:
            'SOS triggered but no emergency contacts configured. Location: ${_locationPermissionDenied ? "Permission denied" : _locationUnavailable ? "GPS unavailable" : address.isNotEmpty ? address : "${position?.latitude}, ${position?.longitude}"}. Offline: ${ConnectivityService.instance.isOffline}.',
        riskScore: 100,
        riskLevel: 'EMERGENCY',
        detectedSignals: AIRiskEngine.instance.result.detectedSignals,
      ));

      if (mounted) {
        setState(() {
          isSending = false;
          statusMessage = _locationPermissionDenied
              ? 'Location permission denied. No GPS coordinates available. Entering Escape Mode.'
              : _locationUnavailable
              ? 'GPS unavailable. No coordinates available. Entering Escape Mode.'
              : 'No Emergency Contacts Found. Entering Escape Mode...';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            content: const Text("No Emergency Contacts Found. Launching Emergency Escape Mode."),
            duration: const Duration(seconds: 3),
          ),
        );

        _autoOpenEscapeMode(contactsCount: 0);
      }
      return;
    }

    final customMsg = SettingsService.instance.emergencyMessage;
    final String message = position != null
        ? NearbyHelpService.formatEmergencyMessage(
            lat: position.latitude,
            lng: position.longitude,
            address: address,
            customNote: customMsg.isNotEmpty ? customMsg : "🚨 IMMEDIATE SOS! I am in grave danger and need urgent emergency assistance.",
          )
        : (customMsg.isNotEmpty ? "$customMsg\n📍 Location unavailable." : "🚨 SOS ALERT!\nI am in danger and need immediate help.\nLocation unavailable.");

    int initiatedCount = 0;
    int composerCount = 0;
    bool permissionDenied = !smsPermission.isGranted;

    for (String raw in rawContacts) {
      final contact = EmergencyContact.fromJson(raw);
      if (contact.phone.isEmpty) continue;

      final result = await NearbyHelpService.sendEmergencySmsDetailed(
        phone: contact.phone,
        message: message,
      );
      switch (result) {
        case SmsHandoffResult.requestAccepted:
          initiatedCount++;
          break;
        case SmsHandoffResult.composerOpened:
          composerCount++;
          break;
        case SmsHandoffResult.permissionDenied:
          permissionDenied = true;
          break;
        case SmsHandoffResult.unavailable:
          break;
      }
    }

    final handoffCount = initiatedCount + composerCount;
    final isDispatched = initiatedCount > 0;
    final resultMessage = initiatedCount > 0
        ? 'Alert request accepted by telephony stack for $initiatedCount contact(s). Carrier delivery pending.'
        : composerCount > 0
        ? 'SMS composer opened for $composerCount contact(s). Must be sent manually; delivery is not confirmed.'
        : permissionDenied
        ? 'SMS permission denied. No SMS handoff was completed.'
        : 'SMS handoff unavailable on this device.';
    final locationMessage = _locationPermissionDenied
        ? ' Location permission denied; no coordinates included.'
        : _locationUnavailable
        ? ' GPS unavailable; alert has no coordinates.'
        : '';
    final networkMessage = ConnectivityService.instance.isOffline
        ? ' (Device is offline; relying on cellular telephony)'
        : '';

    // Record incident timeline entry in SafetyHistoryService
    unawaited(SafetyHistoryService.instance.addEvent(
      eventType: SafetyEventType.smartSosEmergency,
      title: isDispatched
          ? 'Emergency Alert Dispatched'
          : composerCount > 0
              ? 'Emergency Alert Pending (Composer Opened)'
              : 'Emergency Alert Delivery Failed',
      description:
          '$resultMessage$locationMessage$networkMessage Contacts configured: ${rawContacts.length}. Telephony accepted: $initiatedCount, Composer: $composerCount. Reason: ${SmartSosService.instance.result.message}',
      riskScore: 100,
      riskLevel: 'EMERGENCY',
      detectedSignals: AIRiskEngine.instance.result.detectedSignals,
    ));

    if (mounted) {
      setState(() {
        isSending = false;
        // Never report an alert as sent unless telephony request was accepted
        isSent = isDispatched;
        statusMessage = '$resultMessage$locationMessage$networkMessage';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: isDispatched
              ? Colors.blue.shade800
              : composerCount > 0
                  ? Colors.orange.shade800
                  : Colors.red.shade800,
          content: Text(resultMessage + locationMessage + networkMessage),
          duration: const Duration(seconds: 3),
        ),
      );

      // Transition to Emergency Escape Mode
      _autoOpenEscapeMode(contactsCount: handoffCount);
    }
  }

  void _autoOpenEscapeMode({required int contactsCount}) {
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted || _navigatedToEscapeMode) return;
      _navigateToEscapeScreen(contactsCount: contactsCount, replaceRoute: true);
    });
  }

  Future<void> _openEmergencyDialer() async {
    final opened = await NearbyHelpService.makePhoneCall('112');
    if (!mounted) return;
    setState(() {
      statusMessage = opened
          ? 'Dialer opened for 112. Call connection is not confirmed.'
          : 'Emergency dialer unavailable on this device.';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(statusMessage)),
    );
  }

  void _navigateToEscapeScreen({int? contactsCount, bool replaceRoute = false}) {
    if (_navigatedToEscapeMode && replaceRoute) return;
    _navigatedToEscapeMode = true;
    timer?.cancel();

    final escapeScreen = EmergencyEscapeScreen(
      initialContactsNotifiedCount: contactsCount ?? (isSent ? 1 : 0),
      initialPosition: _capturedPosition,
      initialAddress: _capturedAddress,
    );

    if (replaceRoute) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => escapeScreen),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => escapeScreen),
      );
    }
  }

  void startCountdown() {
    timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (countdown > 1) {
        setState(() {
          countdown--;
        });
      } else {
        timer.cancel();
        setState(() {
          countdown = 0;
        });
        await sendSOS();
      }
    });
  }

  // -------------------------------------------------------------------------
  // SMART SOS UI HELPERS
  // -------------------------------------------------------------------------

  Color _smartSosColor(SmartSosLevel level) {
    switch (level) {
      case SmartSosLevel.monitoring:
        return _safeGreen;
      case SmartSosLevel.warning:
        return _warningAmber;
      case SmartSosLevel.prepare:
        return _prepareOrange;
      case SmartSosLevel.emergency:
        return _emergencyRed;
    }
  }

  IconData _smartSosIcon(SmartSosLevel level) {
    switch (level) {
      case SmartSosLevel.monitoring:
        return Icons.shield_rounded;
      case SmartSosLevel.warning:
        return Icons.warning_amber_rounded;
      case SmartSosLevel.prepare:
        return Icons.crisis_alert_rounded;
      case SmartSosLevel.emergency:
        return Icons.emergency_rounded;
    }
  }

  String _smartSosDisplayMessage(SmartSosResult result) {
    switch (result.level) {
      case SmartSosLevel.monitoring:
        return "SheShield AI is actively monitoring your safety signals.";
      case SmartSosLevel.warning:
        return "An unusual safety signal was detected. Stay alert and aware.";
      case SmartSosLevel.prepare:
        return "Multiple unusual safety signals detected. Stay alert.";
      case SmartSosLevel.emergency:
        return "High-risk signals detected. Emergency protection is required.";
    }
  }

  // -------------------------------------------------------------------------
  // BUILD
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.red.shade50,
      appBar: AppBar(
        title: const Text("SOS Emergency"),
        backgroundColor: Colors.red.shade800,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isSent ? Icons.check_circle_rounded : Icons.warning_rounded,
                size: 100,
                color: isSent ? Colors.green : Colors.red,
              ),
              const SizedBox(height: 15),
              Text(
                isSent ? "SOS Handoff Initiated" : "Emergency Alert",
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (!isSent && !isSending && countdown > 0)
                Text(
                  "$countdown",
                  style: const TextStyle(
                    fontSize: 70,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              if (isSending) ...[
                const SizedBox(height: 16),
                const CircularProgressIndicator(color: Colors.red),
                const SizedBox(height: 16),
              ],
              const SizedBox(height: 12),
              Text(
                statusMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isSent ? FontWeight.bold : FontWeight.normal,
                  color: isSent ? Colors.green.shade800 : Colors.black87,
                ),
              ),
              const SizedBox(height: 20),

              // =============================================================
              // SMART SOS STATUS PANEL
              // =============================================================
              _buildSmartSosPanel(),

              const SizedBox(height: 20),

              // Emergency Escape Mode Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFB71C1C),
                    foregroundColor: Colors.white,
                    elevation: 4,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    timer?.cancel();
                    _navigateToEscapeScreen(replaceRoute: false);
                  },
                  icon: const Icon(Icons.directions_run_rounded, size: 24),
                  label: const Text(
                    "🏃 Open Emergency Escape Mode",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (!isSent && !isSending) ...[
                // Send immediately button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      timer?.cancel();
                      sendSOS();
                    },
                    icon: const Icon(Icons.send_rounded),
                    label: const Text(
                      "Send SOS Immediately",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // 112 Police Emergency Fast Dial
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade900,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _openEmergencyDialer,
                  icon: const Icon(Icons.phone_in_talk),
                  label: const Text(
                    "Call Police Emergency (112)",
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // View Nearby Police Stations button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.deepPurple,
                    side: const BorderSide(color: Colors.deepPurple, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    timer?.cancel();
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const NearbyHelpScreen()),
                    );
                  },
                  icon: const Icon(Icons.local_police_rounded),
                  label: const Text(
                    "Nearby Police Stations & Safe Points",
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Cancel / Go back button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: TextButton(
                  onPressed: () {
                    timer?.cancel();
                    if (!isSent) {
                      AIGuardianService.instance.cancelManualSos();
                      SmartSosService.instance.reset();
                    }
                    unawaited(
                      BackgroundGuardianService.instance.dismissEmergencyNotification(),
                    );
                    BackgroundGuardianService.instance.markEmergencyFlowClosed();
                    Navigator.pop(context);
                  },
                  child: Text(
                    isSent ? "Back to Home" : "Cancel SOS",
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // SMART SOS PANEL WIDGET
  // -------------------------------------------------------------------------

  Widget _buildSmartSosPanel() {
    final SmartSosLevel level = _smartSosResult.level;
    final int riskScore = _smartSosResult.riskScore;
    final Color accentColor = _smartSosColor(level);
    final IconData icon = _smartSosIcon(level);
    final String displayMessage = _smartSosDisplayMessage(_smartSosResult);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accentColor.withValues(alpha: 0.08),
            accentColor.withValues(alpha: 0.03),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "SMART SOS",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                        color: _purple,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Status: ${_smartSosResult.title}",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
              // Risk score badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: Text(
                  "$riskScore",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Risk score label
          Text(
            "Risk Score: $riskScore / 100",
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),

          const SizedBox(height: 6),

          // Risk score progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: riskScore / 100.0,
              minHeight: 6,
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(accentColor),
            ),
          ),

          const SizedBox(height: 12),

          // Safety message
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              "\"$displayMessage\"",
              style: TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: Colors.grey.shade800,
                height: 1.4,
              ),
            ),
          ),

          // Show escalation notice for EMERGENCY
          if (level == SmartSosLevel.emergency) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _emergencyRed.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _emergencyRed.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_rounded,
                    color: _emergencyRed,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Smart SOS has escalated to EMERGENCY. SOS is being activated.",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _emergencyRed,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
