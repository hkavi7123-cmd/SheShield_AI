import 'package:flutter/material.dart';

import 'background_guardian_service.dart';
import 'battery_service.dart';
import 'services/settings_service.dart';

/// Dedicated consent, configuration, and status screen for Background Guardian & Shake SOS.
class BackgroundGuardianScreen extends StatefulWidget {
  const BackgroundGuardianScreen({super.key});

  @override
  State<BackgroundGuardianScreen> createState() =>
      _BackgroundGuardianScreenState();
}

class _BackgroundGuardianScreenState extends State<BackgroundGuardianScreen> {
  final BackgroundGuardianService _service = BackgroundGuardianService.instance;
  final SettingsService _settings = SettingsService.instance;

  bool? _locationAllowed;
  bool? _notificationsAllowed;
  bool? _smsAllowed;
  bool? _batteryOptimizationIgnored;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service.initialize();
    _service.addListener(_refresh);
    _settings.addListener(_refresh);
    _refreshPermissions();
  }

  @override
  void dispose() {
    _service.removeListener(_refresh);
    _settings.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
    _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final location = await _service.hasLocationPermission;
    final notifications = await _service.hasNotificationPermission;
    final sms = await _service.hasSmsPermission;
    final batteryIgnored = await _service.isBatteryOptimizationIgnored();
    if (!mounted) return;
    setState(() {
      _locationAllowed = location;
      _notificationsAllowed = notifications;
      _smsAllowed = sms;
      _batteryOptimizationIgnored = batteryIgnored;
    });
  }

  Future<void> _enable() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enable Background Protection?'),
        content: const Text(
          'SheShield AI will run a native Android foreground service with '
          'accelerometer monitoring. Shake-to-trigger SOS will function even '
          'when the screen is locked or the app is minimized.\n\n'
          'Android will display a persistent notification so you know protection '
          'is active, and you can stop monitoring at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Enable Protection'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final error = await _service.start();
    await _refreshPermissions();
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) _showMessage(error);
  }

  Future<void> _disable() async {
    setState(() => _busy = true);
    await _service.stop();
    if (!mounted) return;
    setState(() => _busy = false);
    if (_service.errorMessage != null) _showMessage(_service.errorMessage!);
  }

  Future<void> _openSettings() async {
    await _service.openAppSettings();
    await _refreshPermissions();
  }

  Future<void> _requestBatteryOptimizationExemption() async {
    await _service.requestIgnoreBatteryOptimization();
    await Future.delayed(const Duration(milliseconds: 600));
    await _refreshPermissions();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _permissionRow({
    required String title,
    required String detail,
    required bool? granted,
    VoidCallback? onFix,
    String actionLabel = 'Settings',
  }) {
    final color = granted == true
        ? Colors.green.shade700
        : granted == false
        ? Colors.orange.shade800
        : Colors.grey.shade600;
    final icon = granted == true
        ? Icons.check_circle_rounded
        : granted == false
        ? Icons.error_outline_rounded
        : Icons.hourglass_empty_rounded;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(detail),
      trailing: granted == false
          ? TextButton(
              onPressed: onFix ?? _openSettings,
              child: Text(actionLabel),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _service.isRunning;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = active ? Colors.green.shade700 : const Color(0xFF6C3EF4);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Background Guardian & Shake SOS'),
        backgroundColor: const Color(0xFF6C3EF4),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // 1. PRIMARY STATUS CARD
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1E1E2C) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: accent.withValues(alpha: 0.12),
                      child: Icon(
                        active ? Icons.vibration_rounded : Icons.shield_rounded,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            active ? 'Protection is ACTIVE' : 'Protection is OFF',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            active
                                ? 'Screen-off Shake SOS & Sensor Shield Running'
                                : 'Tap Enable to guard device when screen is locked',
                            style: TextStyle(
                              fontSize: 12,
                              color: active ? Colors.green.shade700 : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: active,
                      activeTrackColor: Colors.green.shade700,
                      onChanged: _busy
                          ? null
                          : (value) => value ? _enable() : _disable(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  active
                      ? 'The Android foreground service is actively monitoring hardware accelerometer spikes with partial wake-lock. Shake detection operates even if screen is locked or app is minimized.'
                      : 'When enabled, Background Guardian keeps accelerometer shake detection, AI Guardian, and configured Safe Zones active while your screen is locked.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (BatteryService.instance.batteryLevel <= 20 &&
                    !BatteryService.instance.isCharging) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (BatteryService.instance.batteryLevel <= 10
                              ? Colors.red
                              : Colors.orange)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: BatteryService.instance.batteryLevel <= 10
                            ? Colors.red
                            : Colors.orange,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.battery_alert_rounded,
                          color: BatteryService.instance.batteryLevel <= 10
                              ? Colors.red
                              : Colors.orange,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            BatteryService.instance.batteryLevel <= 10
                                ? '⚠️ EMERGENCY BATTERY (${BatteryService.instance.batteryLevel}%): Consider charging soon to prevent phone shutdown.'
                                : '⚡ LOW BATTERY (${BatteryService.instance.batteryLevel}%): Background shake detection remains active.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: BatteryService.instance.batteryLevel <= 10
                                  ? Colors.red.shade900
                                  : Colors.orange.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: active ? Colors.red.shade700 : const Color(0xFF6C3EF4),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _busy ? null : (active ? _disable : _enable),
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Icon(active ? Icons.stop_rounded : Icons.shield_rounded),
                    label: Text(
                      _busy
                          ? 'Please wait…'
                          : active
                          ? 'Stop Protection Service'
                          : 'Start Shake & Guardian Protection',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 2. SHAKE SENSITIVITY CONFIGURATION
          Text(
            'Shake-to-SOS Sensitivity',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.speed_rounded, color: Color(0xFF6C3EF4)),
                      const SizedBox(width: 8),
                      Text(
                        'Trigger Sensitivity: ${_settings.shakeSensitivity.toUpperCase()} (${_settings.shakeThreshold.toStringAsFixed(0)} m/s²)',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'low',
                        label: Text('Low'),
                        icon: Icon(Icons.fitness_center_rounded),
                      ),
                      ButtonSegment(
                        value: 'medium',
                        label: Text('Medium'),
                        icon: Icon(Icons.bolt_rounded),
                      ),
                      ButtonSegment(
                        value: 'high',
                        label: Text('High'),
                        icon: Icon(Icons.touch_app_rounded),
                      ),
                    ],
                    selected: {_settings.shakeSensitivity},
                    onSelectionChanged: (Set<String> newSelection) async {
                      final val = newSelection.first;
                      await _settings.setShakeSensitivity(val);
                      await _service.syncNativeConfig();
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _settings.shakeSensitivity == 'high'
                        ? 'High (15 m/s²): Detects moderate quick shakes. Useful when movement is restricted.'
                        : _settings.shakeSensitivity == 'low'
                        ? 'Low (27 m/s²): Requires vigorous shaking. Best for avoiding false alarms during jogging.'
                        : 'Medium (20 m/s²): Recommended balanced setting. Filters ordinary walking and vehicle bumps.',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                  ),
                  const Divider(height: 24),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Resume Protection After Phone Reboot', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Automatically restores background shake protection when Android finishes booting.'),
                    value: _settings.resumeProtectionOnBoot,
                    onChanged: (val) async {
                      await _settings.setResumeProtectionOnBoot(val);
                      await _service.syncNativeConfig();
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 2B. EMERGENCY CONFIRMATION & FALSE-ALARM PROTECTION
          Text(
            'Emergency Confirmation & False-Alarm Prevention',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.timer_outlined, color: Color(0xFF6C3EF4)),
                      const SizedBox(width: 8),
                      Text(
                        'Dispatch Mode: ${_settings.isAutoDispatchEnabled ? "Auto-Dispatch (Countdown)" : "Manual Confirmation"}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'auto_dispatch',
                        label: Text('Auto-Dispatch'),
                        icon: Icon(Icons.send_rounded),
                      ),
                      ButtonSegment(
                        value: 'manual_confirmation',
                        label: Text('Manual Only'),
                        icon: Icon(Icons.touch_app_rounded),
                      ),
                    ],
                    selected: {_settings.emergencyConfirmationMode},
                    onSelectionChanged: (Set<String> newSelection) async {
                      final val = newSelection.first;
                      await _settings.setEmergencyConfirmationMode(val);
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _settings.isAutoDispatchEnabled
                        ? 'Auto-Dispatch (${_settings.sosCountdown}s SOS Countdown): When a shake is detected (open, minimized, or locked), the 5-second SOS countdown starts with an option to cancel. If not cancelled, SOS alerts and GPS coordinates are automatically dispatched.'
                        : 'Manual Confirmation Only: When a shake is detected, emergency warnings appear on screen and in notifications, but SOS alerts are NEVER sent unless you explicitly tap "SEND SOS NOW". Best for zero accidental messages.',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700, height: 1.35),
                  ),
                  if (_settings.isAutoDispatchEnabled) ...[
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Confirmation Countdown:",
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        DropdownButton<int>(
                          value: _settings.emergencyCountdownSeconds,
                          items: const [
                            DropdownMenuItem(value: 5, child: Text("5 Seconds")),
                            DropdownMenuItem(value: 10, child: Text("10 Seconds (Recommended)")),
                            DropdownMenuItem(value: 15, child: Text("15 Seconds")),
                          ],
                          onChanged: (val) async {
                            if (val != null) {
                              await _settings.setEmergencyCountdownSeconds(val);
                              if (mounted) setState(() {});
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 3. PERMISSIONS & BATTERY OPTIMIZATION
          Text(
            'System Permissions & Reliability',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  _permissionRow(
                    title: 'Persistent notification',
                    detail: 'Required by Android to keep foreground service running.',
                    granted: _notificationsAllowed,
                  ),
                  const Divider(height: 1),
                  _permissionRow(
                    title: 'Location while active',
                    detail: 'Supplies accurate GPS coordinates to emergency contacts.',
                    granted: _locationAllowed,
                  ),
                  const Divider(height: 1),
                  _permissionRow(
                    title: 'Direct Emergency SMS',
                    detail: 'Required to dispatch SOS SMS automatically while screen is locked.',
                    granted: _smsAllowed,
                    actionLabel: 'Grant',
                    onFix: () async {
                      await _service.requestSmsPermission();
                      await _refreshPermissions();
                    },
                  ),
                  const Divider(height: 1),
                  _permissionRow(
                    title: 'Battery Optimization',
                    detail: _batteryOptimizationIgnored == true
                        ? 'Unrestricted: Android will not pause shake detection during sleep.'
                        : 'Optimized: Android may pause sensors after extended screen-off.',
                    granted: _batteryOptimizationIgnored,
                    actionLabel: 'Allow Unrestricted',
                    onFix: _requestBatteryOptimizationExemption,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 4. TRANSPARENT DEVICE LIMITATIONS
          Text(
            'Important Hardware & Safety Facts',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Card(
            color: dark ? const Color(0xFF232232) : const Color(0xFFF1EEFB),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: Color(0xFF6C3EF4)),
                      const SizedBox(width: 8),
                      Text(
                        'Verified Technical Capabilities',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: dark ? Colors.white : const Color(0xFF3B1E8A),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('✅ Works while screen is locked and turned off (using Android foreground service & partial wake lock).'),
                  const SizedBox(height: 4),
                  const Text('✅ Works when SheShield AI is minimized or another app is open.'),
                  const SizedBox(height: 4),
                  const Text('✅ Multi-spike filtering & cooldown prevent false positives from single drops and duplicate SOS alerts.'),
                  const SizedBox(height: 4),
                  const Text('⚠️ OEM Restrictions: Xiaomi (MIUI/HyperOS), Samsung, Oppo, Vivo, and OnePlus may throttle background services unless Battery Optimization is set to Unrestricted / Autostart is allowed.'),
                  const SizedBox(height: 4),
                  const Text('❌ CANNOT run after Force Stop in Android Settings or when the phone is powered off.'),
                  const SizedBox(height: 4),
                  const Text('❌ Video recording cannot operate silently in background due to Android 14+ OS privacy restrictions.'),
                ],
              ),
            ),
          ),

          if (_service.errorMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.red),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _service.errorMessage!,
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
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
