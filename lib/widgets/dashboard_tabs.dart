import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../ai_guardian_service.dart';
import '../background_guardian_screen.dart';
import '../background_guardian_service.dart';
import '../battery_safety_screen.dart';
import '../battery_service.dart';
import '../connectivity_service.dart';
import '../emergency_contact_screen.dart';
import '../live_location_screen.dart';
import '../live_location_sharing_screen.dart';
import '../movement_detection_screen.dart';
import '../nearby_help_screen.dart';
import '../nearby_police_screen.dart';
import '../recording_history_screen.dart';
import '../safe_zone_monitor.dart';
import '../safe_zone_screen.dart';
import '../safety_history_screen.dart';
import '../screens/ai_guardian_screen.dart';
import '../screens/emergency_escape_screen.dart';
import '../screens/settings_screen.dart';
import '../services/safety_decision_engine.dart';
import '../services/settings_service.dart';
import '../smart_movement_detection_screen.dart';
import '../transport_detection_screen.dart';
import '../voice_detection_screen.dart';

/// Shared palette and layout tokens for the SheShield AI dashboard.
class DashboardTokens {
  static const Color primaryPurple = Color(0xFF6C3EF4);
  static const Color primaryPurpleDark = Color(0xFF4F27C8);
  static const Color softLavender = Color(0xFFF6F4FE);
  static const Color accentGreen = Color(0xFF10B981);
  static const Color accentOrange = Color(0xFFF97316);
  static const Color accentRed = Color(0xFFEF4444);
  static const Color accentTeal = Color(0xFF0D9488);
  static const Color accentBlue = Color(0xFF2563EB);

  static Color bgColor(bool isDark) =>
      isDark ? const Color(0xFF0F0E17) : softLavender;

  static Color surfaceColor(bool isDark) =>
      isDark ? const Color(0xFF1B192A) : Colors.white;

  static Color borderColor(bool isDark) =>
      isDark ? const Color(0xFF2C2849) : const Color(0xFFE8E2FA);

  static Color textPrimary(bool isDark) =>
      isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1A162B);

  static Color textSecondary(bool isDark) =>
      isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B6580);
}

// =============================================================================
// TAB 0: HOME DASHBOARD
// =============================================================================

class DashboardHomeTab extends StatelessWidget {
  final String userName;
  final Animation<double> pulseAnimation;
  final bool shakeShieldEnabled;
  final ValueChanged<bool> onShakeShieldChanged;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenSos;

  const DashboardHomeTab({
    super.key,
    required this.userName,
    required this.pulseAnimation,
    required this.shakeShieldEnabled,
    required this.onShakeShieldChanged,
    required this.onSelectTab,
    required this.onOpenSos,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final guardian = AIGuardianService.instance.snapshot;
    final dstResult = SafetyDecisionEngine.instance.result;
    final isBackgroundActive = BackgroundGuardianService.instance.isRunning;
    final safeZone = SafeZoneMonitor.instance.snapshot;
    final battery = BatteryService.instance;
    final settings = SettingsService.instance;

    final int activeLayers =
        (shakeShieldEnabled ? 1 : 0) +
        (isBackgroundActive ? 1 : 0) +
        (guardian.isProtectionActive ? 1 : 0);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Greeting & Live Safety Status Hero Card
          _SafetyStatusCard(
            userName: userName,
            activeLayers: activeLayers,
            isGuardianActive: guardian.isProtectionActive,
            guardianLabel: guardian.state.label,
            dstLabel: dstResult.assessmentLevel.label,
            isBackgroundActive: isBackgroundActive,
            safeZoneState: safeZone.state,
            safeZoneName: safeZone.activeZoneName,
            batteryLevel: battery.batteryLevel,
            isDark: isDark,
            onTapGuardian: () => _push(context, const AIGuardianScreen()),
          ),

          const SizedBox(height: 14),

          // 2. Prominent Emergency SOS Button
          _ProminentSosButton(
            pulseAnimation: pulseAnimation,
            countdownSeconds: settings.sosCountdown,
            onPressed: onOpenSos,
          ),

          const SizedBox(height: 18),

          // 3. Protection Center (Shake Shield, Background Guardian, AI Guardian)
          _SectionHeader(
            title: 'Protection Center',
            actionLabel: 'Open Center',
            isDark: isDark,
            onAction: () => onSelectTab(1),
          ),
          const SizedBox(height: 10),
          _ProtectionCenterHomeGroup(
            shakeShieldEnabled: shakeShieldEnabled,
            onShakeShieldChanged: onShakeShieldChanged,
            isBackgroundActive: isBackgroundActive,
            isGuardianActive: guardian.isProtectionActive,
            guardianStateLabel: guardian.state.label,
            dstLevelLabel: dstResult.assessmentLevel.label,
            sensitivityLabel: settings.shakeSensitivity.toUpperCase(),
            isDark: isDark,
          ),

          const SizedBox(height: 18),

          // 4. Location & Navigation (Live Location, Safe Zone, Safe Route)
          _SectionHeader(
            title: 'Location & Navigation',
            actionLabel: 'View All',
            isDark: isDark,
            onAction: () => onSelectTab(2),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickModuleCard(
                  title: 'Live Location',
                  subtitle: guardian.locationState.label,
                  statusText: guardian.locationState == LocationSignalState.active
                      ? 'GPS LIVE'
                      : 'MAP',
                  icon: Icons.my_location_rounded,
                  accentColor: DashboardTokens.accentTeal,
                  isActive: guardian.locationState == LocationSignalState.active,
                  isDark: isDark,
                  onTap: () => _push(context, const LiveLocationScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickModuleCard(
                  title: 'Safe Zone',
                  subtitle: safeZone.state == SafeZoneState.inside
                      ? (safeZone.activeZoneName ?? 'Inside Zone')
                      : safeZone.state == SafeZoneState.outside
                      ? 'Outside Zone'
                      : 'Geofences',
                  statusText: safeZone.state == SafeZoneState.inside
                      ? 'IN ZONE'
                      : safeZone.state == SafeZoneState.outside
                      ? 'OUTSIDE'
                      : 'READY',
                  icon: Icons.fmd_good_rounded,
                  accentColor: safeZone.state == SafeZoneState.outside
                      ? DashboardTokens.accentRed
                      : DashboardTokens.primaryPurple,
                  isActive: safeZone.state == SafeZoneState.inside,
                  isDark: isDark,
                  onTap: () => _push(context, const SafeZoneScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickModuleCard(
                  title: 'Safe Route',
                  subtitle: guardian.routeState.label,
                  statusText: guardian.routeState == RouteSignalState.unusual
                      ? 'ALERT'
                      : 'TRANSIT',
                  icon: Icons.alt_route_rounded,
                  accentColor: guardian.routeState == RouteSignalState.unusual
                      ? DashboardTokens.accentOrange
                      : DashboardTokens.accentBlue,
                  isActive: guardian.routeState == RouteSignalState.normal,
                  isDark: isDark,
                  onTap: () => _push(context, const TransportDetectionScreen()),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // 5. Emergency Assistance (Contacts, Nearby Police, Escape Mode)
          _SectionHeader(
            title: 'Emergency Assistance',
            actionLabel: 'View All',
            isDark: isDark,
            onAction: () => onSelectTab(3),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickModuleCard(
                  title: 'Contacts',
                  subtitle: 'SOS Alert List',
                  statusText: 'TRUSTED',
                  icon: Icons.contacts_rounded,
                  accentColor: DashboardTokens.primaryPurple,
                  isActive: false,
                  isDark: isDark,
                  onTap: () => _push(context, const EmergencyContactScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickModuleCard(
                  title: 'Nearby Police',
                  subtitle: 'Safe Points',
                  statusText: '112 / MAP',
                  icon: Icons.local_police_rounded,
                  accentColor: DashboardTokens.accentBlue,
                  isActive: false,
                  isDark: isDark,
                  onTap: () => _push(context, const NearbyPoliceScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickModuleCard(
                  title: 'Escape Mode',
                  subtitle: 'Rapid Exit',
                  statusText: 'HIGH RISK',
                  icon: Icons.directions_run_rounded,
                  accentColor: DashboardTokens.accentRed,
                  isActive: false,
                  isDark: isDark,
                  onTap: () => _push(context, const EmergencyEscapeScreen()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// TAB 1: PROTECTION CENTER
// =============================================================================

class DashboardProtectionTab extends StatelessWidget {
  final bool shakeShieldEnabled;
  final ValueChanged<bool> onShakeShieldChanged;

  const DashboardProtectionTab({
    super.key,
    required this.shakeShieldEnabled,
    required this.onShakeShieldChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final guardian = AIGuardianService.instance.snapshot;
    final dst = SafetyDecisionEngine.instance.result;
    final bgRunning = BackgroundGuardianService.instance.isRunning;
    final battery = BatteryService.instance;
    final settings = SettingsService.instance;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        _TabHeroBanner(
          title: 'Protection Center',
          subtitle:
              'Real-time multi-sensor safety shields powered by Dempster–Shafer fusion.',
          badgeText: 'DST: ${dst.assessmentLevel.label}',
          icon: Icons.shield_rounded,
          accentColor: DashboardTokens.primaryPurple,
          isDark: isDark,
        ),
        const SizedBox(height: 14),
        _SectionHeader(title: 'Core Protection Shields', isDark: isDark),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Shake Shield',
          subtitle: shakeShieldEnabled
              ? 'Sensitivity: ${settings.shakeSensitivity.toUpperCase()} (${settings.shakeThreshold.toStringAsFixed(0)} m/s²) • ${bgRunning ? "Background & Foreground Active" : "Foreground Active"}'
              : 'Foreground shake trigger is disabled. Tap to configure.',
          statusLabel: shakeShieldEnabled
              ? (bgRunning ? 'BG + FG' : 'ACTIVE')
              : 'OFF',
          icon: Icons.vibration_rounded,
          accentColor: shakeShieldEnabled
              ? DashboardTokens.accentOrange
              : Colors.grey,
          isActive: shakeShieldEnabled,
          isDark: isDark,
          trailing: Switch.adaptive(
            value: shakeShieldEnabled,
            activeTrackColor: DashboardTokens.accentOrange,
            onChanged: onShakeShieldChanged,
          ),
          onTap: () => _push(context, const BackgroundGuardianScreen()),
        ),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Background Guardian',
          subtitle: bgRunning
              ? 'Native Android foreground service active even when minimized or locked.'
              : 'Paused. Enable for screen-off & minimized Shake SOS protection.',
          statusLabel: bgRunning ? 'RUNNING' : 'PAUSED',
          icon: Icons.phonelink_lock_rounded,
          accentColor: bgRunning
              ? DashboardTokens.accentGreen
              : DashboardTokens.primaryPurple,
          isActive: bgRunning,
          isDark: isDark,
          onTap: () => _push(context, const BackgroundGuardianScreen()),
        ),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'AI Guardian',
          subtitle: guardian.isProtectionActive
              ? '${guardian.state.label} • Belief ${(dst.beliefEmergency * 100).toStringAsFixed(0)}% • Risk ${guardian.riskScore}/100'
              : 'Standby mode • Tap to start multi-signal DST guardian.',
          statusLabel: guardian.isProtectionActive
              ? dst.assessmentLevel.label
              : 'STANDBY',
          icon: Icons.psychology_rounded,
          accentColor: DashboardTokens.primaryPurple,
          isActive: guardian.isProtectionActive,
          isDark: isDark,
          onTap: () => _push(context, const AIGuardianScreen()),
        ),
        const SizedBox(height: 18),
        _SectionHeader(title: 'Intelligent Sensor Suite', isDark: isDark),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SecondaryModuleCard(
                title: 'Voice Detection',
                subtitle: guardian.voiceState.label,
                icon: Icons.record_voice_over_rounded,
                color: DashboardTokens.primaryPurple,
                isDark: isDark,
                onTap: () => _push(context, const VoiceDetectionScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SecondaryModuleCard(
                title: 'Motion Spikes',
                subtitle: guardian.movementState.label,
                icon: Icons.sensors_rounded,
                color: DashboardTokens.accentTeal,
                isDark: isDark,
                onTap: () => _push(context, const MovementDetectionScreen()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SecondaryModuleCard(
                title: 'Smart Movement',
                subtitle: 'Activity classifier',
                icon: Icons.directions_run_rounded,
                color: DashboardTokens.accentBlue,
                isDark: isDark,
                onTap: () =>
                    _push(context, const SmartMovementDetectionScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SecondaryModuleCard(
                title: 'Battery Shield',
                subtitle: '${battery.batteryLevel}% • ${battery.currentMode.label}',
                icon: Icons.battery_charging_full_rounded,
                color: DashboardTokens.accentGreen,
                isDark: isDark,
                onTap: () => _push(context, const BatterySafetyScreen()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 2: LOCATION & NAVIGATION
// =============================================================================

class DashboardLocationTab extends StatelessWidget {
  const DashboardLocationTab({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final guardian = AIGuardianService.instance.snapshot;
    final safeZone = SafeZoneMonitor.instance.snapshot;
    final isOffline = ConnectivityService.instance.isOffline;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        _TabHeroBanner(
          title: 'Location & Navigation',
          subtitle: isOffline
              ? 'Offline mode detected. GPS radar & SMS fallback remain ready.'
              : 'Live GPS tracking, Safe Zone perimeters, and transit route safety.',
          badgeText: guardian.locationState.label.toUpperCase(),
          icon: Icons.location_on_rounded,
          accentColor: DashboardTokens.accentTeal,
          isDark: isDark,
        ),
        const SizedBox(height: 14),
        _SectionHeader(title: 'Location & Route Tools', isDark: isDark),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Live Location & GPS Radar',
          subtitle: guardian.latitude != null && guardian.longitude != null
              ? 'Active GPS fix • Speed ${guardian.currentSpeedKmh.toStringAsFixed(1)} km/h'
              : 'View your live map coordinates and share location via SMS.',
          statusLabel: guardian.locationState == LocationSignalState.active
              ? 'LIVE GPS'
              : 'OPEN MAP',
          icon: Icons.my_location_rounded,
          accentColor: DashboardTokens.accentTeal,
          isActive: guardian.locationState == LocationSignalState.active,
          isDark: isDark,
          onTap: () => _push(context, const LiveLocationScreen()),
        ),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Safe Zone Geofencing',
          subtitle: safeZone.state == SafeZoneState.inside
              ? 'Currently inside: ${safeZone.activeZoneName ?? "Safe Zone"}'
              : safeZone.state == SafeZoneState.outside
              ? 'Outside configured Safe Zone perimeter'
              : 'Configure home, campus, or work safety zones.',
          statusLabel: safeZone.state == SafeZoneState.inside
              ? 'IN ZONE'
              : safeZone.state == SafeZoneState.outside
              ? 'OUTSIDE'
              : 'SETUP',
          icon: Icons.fmd_good_rounded,
          accentColor: safeZone.state == SafeZoneState.outside
              ? DashboardTokens.accentRed
              : DashboardTokens.primaryPurple,
          isActive: safeZone.state == SafeZoneState.inside,
          isDark: isDark,
          onTap: () => _push(context, const SafeZoneScreen()),
        ),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Safe Route & Transit Shield',
          subtitle:
              'Route status: ${guardian.routeState.label} • Detects unexpected route or speed anomalies.',
          statusLabel: guardian.routeState == RouteSignalState.unusual
              ? 'ANOMALY'
              : 'MONITOR',
          icon: Icons.alt_route_rounded,
          accentColor: guardian.routeState == RouteSignalState.unusual
              ? DashboardTokens.accentOrange
              : DashboardTokens.accentBlue,
          isActive: guardian.routeState == RouteSignalState.normal,
          isDark: isDark,
          onTap: () => _push(context, const TransportDetectionScreen()),
        ),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Live Location Sharing',
          subtitle:
              'Create a real-time Firebase tracking session link for trusted family or friends.',
          statusLabel: 'SHARE LINK',
          icon: Icons.share_location_rounded,
          accentColor: DashboardTokens.primaryPurple,
          isActive: false,
          isDark: isDark,
          onTap: () => _push(context, const LiveLocationSharingScreen()),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 3: EMERGENCY ASSISTANCE
// =============================================================================

class DashboardAssistanceTab extends StatelessWidget {
  final VoidCallback onOpenSos;

  const DashboardAssistanceTab({
    super.key,
    required this.onOpenSos,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        _TabHeroBanner(
          title: 'Emergency Assistance',
          subtitle:
              'Fast access to trusted contacts, nearby police stations, helplines, and escape mode.',
          badgeText: '24/7 READY',
          icon: Icons.emergency_rounded,
          accentColor: DashboardTokens.accentRed,
          isDark: isDark,
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: DashboardTokens.accentRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: onOpenSos,
            icon: const Icon(Icons.emergency_rounded, size: 22),
            label: const Text(
              'TRIGGER EMERGENCY SOS',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _SectionHeader(title: 'Rapid Response Tools', isDark: isDark),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Emergency Contacts',
          subtitle:
              'Manage up to 10 trusted contacts who receive instant SOS SMS and GPS links.',
          statusLabel: 'CONTACTS',
          icon: Icons.contacts_rounded,
          accentColor: DashboardTokens.primaryPurple,
          isActive: false,
          isDark: isDark,
          onTap: () => _push(context, const EmergencyContactScreen()),
        ),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Nearby Police Stations',
          subtitle:
              'Locate nearest police stations with distance, navigation, and 112 fast-dial.',
          statusLabel: 'POLICE',
          icon: Icons.local_police_rounded,
          accentColor: DashboardTokens.accentBlue,
          isActive: false,
          isDark: isDark,
          onTap: () => _push(context, const NearbyPoliceScreen()),
        ),
        const SizedBox(height: 10),
        _FeatureTileCard(
          title: 'Emergency Escape Mode',
          subtitle:
              'High-visibility escape guidance to the nearest safe shelter, hospital, or station.',
          statusLabel: 'ESCAPE',
          icon: Icons.directions_run_rounded,
          accentColor: DashboardTokens.accentRed,
          isActive: false,
          isDark: isDark,
          onTap: () => _push(context, const EmergencyEscapeScreen()),
        ),
        const SizedBox(height: 18),
        _SectionHeader(title: 'Helplines & Evidence', isDark: isDark),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SecondaryModuleCard(
                title: 'Helplines',
                subtitle: '112 • 1091 • 181',
                icon: Icons.support_agent_rounded,
                color: DashboardTokens.accentBlue,
                isDark: isDark,
                onTap: () => _push(context, const NearbyHelpScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SecondaryModuleCard(
                title: 'Recordings',
                subtitle: 'Audio & Video Vault',
                icon: Icons.video_library_rounded,
                color: DashboardTokens.primaryPurple,
                isDark: isDark,
                onTap: () => _push(context, const RecordingHistoryScreen()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 4: PROFILE & SETTINGS
// =============================================================================

class DashboardProfileTab extends StatelessWidget {
  final User? user;
  final String userName;
  final VoidCallback onLogout;

  const DashboardProfileTab({
    super.key,
    required this.user,
    required this.userName,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = SettingsService.instance;
    final surface = DashboardTokens.surfaceColor(isDark);
    final border = DashboardTokens.borderColor(isDark);
    final textPrimary = DashboardTokens.textPrimary(isDark);
    final textSecondary = DashboardTokens.textSecondary(isDark);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        // User Profile Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                DashboardTokens.primaryPurple,
                DashboardTokens.primaryPurpleDark,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: DashboardTokens.primaryPurple.withValues(alpha: 0.28),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                child: Text(
                  userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      user?.email ?? 'Signed in to SheShield AI',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Quick Config Snapshot
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MiniStat(
                label: 'SOS Timer',
                value: '${settings.sosCountdown}s',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
              _MiniStat(
                label: 'Shake',
                value: settings.shakeSensitivity.toUpperCase(),
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
              _MiniStat(
                label: 'Theme',
                value: settings.themeMode.name.toUpperCase(),
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        _SectionHeader(title: 'Account & Tools', isDark: isDark),
        const SizedBox(height: 10),

        Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _ProfileMenuTile(
                icon: Icons.settings_rounded,
                color: DashboardTokens.primaryPurple,
                title: 'App Settings & Preferences',
                subtitle: 'SOS countdown, alerts, theme & language',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () => _push(context, const SettingsScreen()),
              ),
              Divider(height: 1, color: border),
              _ProfileMenuTile(
                icon: Icons.phonelink_lock_rounded,
                color: DashboardTokens.accentGreen,
                title: 'Background Guardian & Shake Config',
                subtitle: 'Sensitivity, reboot resume & battery exemption',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () => _push(context, const BackgroundGuardianScreen()),
              ),
              Divider(height: 1, color: border),
              _ProfileMenuTile(
                icon: Icons.timeline_rounded,
                color: DashboardTokens.accentBlue,
                title: 'Safety Timeline',
                subtitle: 'Review past SOS alerts and protection logs',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () => _push(context, const SafetyHistoryScreen()),
              ),
              Divider(height: 1, color: border),
              _ProfileMenuTile(
                icon: Icons.video_library_rounded,
                color: DashboardTokens.primaryPurple,
                title: 'Recording History',
                subtitle: 'Private emergency audio & video evidence',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () => _push(context, const RecordingHistoryScreen()),
              ),
              Divider(height: 1, color: border),
              _ProfileMenuTile(
                icon: Icons.battery_saver_rounded,
                color: DashboardTokens.accentTeal,
                title: 'Battery-Aware Safety Mode',
                subtitle:
                    '${BatteryService.instance.batteryLevel}% • ${BatteryService.instance.currentMode.label}',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () => _push(context, const BatterySafetyScreen()),
              ),
              Divider(height: 1, color: border),
              _ProfileMenuTile(
                icon: Icons.logout_rounded,
                color: DashboardTokens.accentRed,
                title: 'Log Out',
                subtitle: 'Sign out and stop active background monitoring',
                textPrimary: DashboardTokens.accentRed,
                textSecondary: textSecondary,
                onTap: onLogout,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// REUSABLE UI COMPONENTS
// =============================================================================

void _push(BuildContext context, Widget page) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => page),
  );
}

class _SafetyStatusCard extends StatelessWidget {
  final String userName;
  final int activeLayers;
  final bool isGuardianActive;
  final String guardianLabel;
  final String dstLabel;
  final bool isBackgroundActive;
  final SafeZoneState safeZoneState;
  final String? safeZoneName;
  final int batteryLevel;
  final bool isDark;
  final VoidCallback onTapGuardian;

  const _SafetyStatusCard({
    required this.userName,
    required this.activeLayers,
    required this.isGuardianActive,
    required this.guardianLabel,
    required this.dstLabel,
    required this.isBackgroundActive,
    required this.safeZoneState,
    required this.safeZoneName,
    required this.batteryLevel,
    required this.isDark,
    required this.onTapGuardian,
  });

  @override
  Widget build(BuildContext context) {
    final surface = DashboardTokens.surfaceColor(isDark);
    final border = DashboardTokens.borderColor(isDark);
    final textPrimary = DashboardTokens.textPrimary(isDark);
    final textSecondary = DashboardTokens.textSecondary(isDark);

    final bool anyShieldActive = activeLayers > 0;
    final Color statusColor = anyShieldActive
        ? DashboardTokens.accentGreen
        : DashboardTokens.primaryPurple;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: DashboardTokens.primaryPurple.withValues(
              alpha: isDark ? 0.14 : 0.06,
            ),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: statusColor, width: 2),
                ),
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor:
                      DashboardTokens.primaryPurple.withValues(alpha: 0.12),
                  child: Text(
                    userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: DashboardTokens.primaryPurple,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello, $userName',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      anyShieldActive
                          ? '$activeLayers/3 Protection Shields Active'
                          : 'Protection Standby • Ready to Activate',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: onTapGuardian,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isGuardianActive
                            ? Icons.verified_user_rounded
                            : Icons.shield_outlined,
                        size: 15,
                        color: statusColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isGuardianActive ? guardianLabel : 'Standby',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: border),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _StatusChip(
                icon: Icons.psychology_rounded,
                label: 'DST: $dstLabel',
                color: DashboardTokens.primaryPurple,
                textSecondary: textSecondary,
              ),
              _StatusChip(
                icon: Icons.phonelink_lock_rounded,
                label: isBackgroundActive ? 'Bg Guard: ON' : 'Bg Guard: OFF',
                color: isBackgroundActive
                    ? DashboardTokens.accentGreen
                    : textSecondary,
                textSecondary: textSecondary,
              ),
              _StatusChip(
                icon: Icons.fmd_good_rounded,
                label: safeZoneState == SafeZoneState.inside
                    ? 'Zone: ${safeZoneName ?? "Safe"}'
                    : safeZoneState == SafeZoneState.outside
                    ? 'Zone: Outside'
                    : 'Zone: Ready',
                color: safeZoneState == SafeZoneState.outside
                    ? DashboardTokens.accentRed
                    : DashboardTokens.accentTeal,
                textSecondary: textSecondary,
              ),
              _StatusChip(
                icon: Icons.battery_std_rounded,
                label: '$batteryLevel%',
                color: batteryLevel <= 20
                    ? DashboardTokens.accentOrange
                    : DashboardTokens.accentGreen,
                textSecondary: textSecondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color textSecondary;

  const _StatusChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProminentSosButton extends StatelessWidget {
  final Animation<double> pulseAnimation;
  final int countdownSeconds;
  final VoidCallback onPressed;

  const _ProminentSosButton({
    required this.pulseAnimation,
    required this.countdownSeconds,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulseAnimation,
      builder: (context, child) {
        return Transform.scale(scale: pulseAnimation.value, child: child);
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFFFF3B30), Color(0xFFD92323)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: DashboardTokens.accentRed.withValues(alpha: 0.35),
              blurRadius: 18,
              spreadRadius: 1,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.emergency_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TRIGGER EMERGENCY SOS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Starts ${countdownSeconds}s countdown • Alerts contacts & GPS',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final bool isDark;
  final VoidCallback? onAction;

  const _SectionHeader({
    required this.title,
    this.actionLabel,
    required this.isDark,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
              color: DashboardTokens.textPrimary(isDark),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(width: 8),
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: DashboardTokens.primaryPurple,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ProtectionCenterHomeGroup extends StatelessWidget {
  final bool shakeShieldEnabled;
  final ValueChanged<bool> onShakeShieldChanged;
  final bool isBackgroundActive;
  final bool isGuardianActive;
  final String guardianStateLabel;
  final String dstLevelLabel;
  final String sensitivityLabel;
  final bool isDark;

  const _ProtectionCenterHomeGroup({
    required this.shakeShieldEnabled,
    required this.onShakeShieldChanged,
    required this.isBackgroundActive,
    required this.isGuardianActive,
    required this.guardianStateLabel,
    required this.dstLevelLabel,
    required this.sensitivityLabel,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _FeatureTileCard(
          title: 'Shake Shield',
          subtitle: shakeShieldEnabled
              ? '$sensitivityLabel • ${isBackgroundActive ? "Background active" : "Foreground active"}'
              : 'Tap switch to enable shake detection',
          statusLabel: shakeShieldEnabled
              ? (isBackgroundActive ? 'BG ACTIVE' : 'ACTIVE')
              : 'OFF',
          icon: Icons.vibration_rounded,
          accentColor: shakeShieldEnabled
              ? DashboardTokens.accentOrange
              : Colors.grey,
          isActive: shakeShieldEnabled,
          isDark: isDark,
          trailing: Switch.adaptive(
            value: shakeShieldEnabled,
            activeTrackColor: DashboardTokens.accentOrange,
            onChanged: onShakeShieldChanged,
          ),
          onTap: () => _push(context, const BackgroundGuardianScreen()),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _QuickModuleCard(
                title: 'Background Guardian',
                subtitle: isBackgroundActive
                    ? 'Screen-off active'
                    : 'Screen-off ready',
                statusText: isBackgroundActive ? 'ON' : 'OFF',
                icon: Icons.phonelink_lock_rounded,
                accentColor: isBackgroundActive
                    ? DashboardTokens.accentGreen
                    : DashboardTokens.primaryPurple,
                isActive: isBackgroundActive,
                isDark: isDark,
                onTap: () => _push(context, const BackgroundGuardianScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickModuleCard(
                title: 'AI Guardian',
                subtitle: isGuardianActive
                    ? guardianStateLabel
                    : 'Standby • DST',
                statusText: dstLevelLabel,
                icon: Icons.shield_rounded,
                accentColor: DashboardTokens.primaryPurple,
                isActive: isGuardianActive,
                isDark: isDark,
                onTap: () => _push(context, const AIGuardianScreen()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuickModuleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String statusText;
  final IconData icon;
  final Color accentColor;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const _QuickModuleCard({
    required this.title,
    required this.subtitle,
    required this.statusText,
    required this.icon,
    required this.accentColor,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final surface = DashboardTokens.surfaceColor(isDark);
    final border = DashboardTokens.borderColor(isDark);
    final textPrimary = DashboardTokens.textPrimary(isDark);
    final textSecondary = DashboardTokens.textSecondary(isDark);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 118,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isActive ? accentColor.withValues(alpha: 0.45) : border,
            width: isActive ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: DashboardTokens.primaryPurple.withValues(
                alpha: isDark ? 0.14 : 0.04,
              ),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: accentColor),
                ),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureTileCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String statusLabel;
  final IconData icon;
  final Color accentColor;
  final bool isActive;
  final bool isDark;
  final Widget? trailing;
  final VoidCallback onTap;

  const _FeatureTileCard({
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    required this.icon,
    required this.accentColor,
    required this.isActive,
    required this.isDark,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final surface = DashboardTokens.surfaceColor(isDark);
    final border = DashboardTokens.borderColor(isDark);
    final textPrimary = DashboardTokens.textPrimary(isDark);
    final textSecondary = DashboardTokens.textSecondary(isDark);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isActive ? accentColor.withValues(alpha: 0.45) : border,
            width: isActive ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: DashboardTokens.primaryPurple.withValues(
                alpha: isDark ? 0.14 : 0.04,
              ),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 22, color: accentColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textSecondary,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              trailing!,
            ] else ...[
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                color: textSecondary,
                size: 20,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SecondaryModuleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  const _SecondaryModuleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final surface = DashboardTokens.surfaceColor(isDark);
    final border = DashboardTokens.borderColor(isDark);
    final textPrimary = DashboardTokens.textPrimary(isDark);
    final textSecondary = DashboardTokens.textSecondary(isDark);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 104,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: DashboardTokens.primaryPurple.withValues(
                alpha: isDark ? 0.12 : 0.04,
              ),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 10.5, color: textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TabHeroBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final String badgeText;
  final IconData icon;
  final Color accentColor;
  final bool isDark;

  const _TabHeroBanner({
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.icon,
    required this.accentColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final surface = DashboardTokens.surfaceColor(isDark);
    final border = DashboardTokens.borderColor(isDark);
    final textPrimary = DashboardTokens.textPrimary(isDark);
    final textSecondary = DashboardTokens.textSecondary(isDark);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: DashboardTokens.primaryPurple.withValues(
              alpha: isDark ? 0.14 : 0.05,
            ),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 24, color: accentColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color textPrimary;
  final Color textSecondary;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ProfileMenuTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onTap;

  const _ProfileMenuTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.textPrimary,
    required this.textSecondary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 11.5, color: textSecondary),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: textSecondary,
        size: 20,
      ),
      onTap: onTap,
    );
  }
}
