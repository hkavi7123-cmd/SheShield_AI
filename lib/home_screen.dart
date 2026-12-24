import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'services/settings_service.dart';
import 'login_screen.dart';
import 'sos_screen.dart';
import 'shake_detector_service.dart';
import 'ai_guardian_service.dart';
import 'screens/settings_screen.dart';
import 'safety_history_screen.dart';
import 'safe_zone_monitor.dart';
import 'safe_zone_service.dart';
import 'live_location_sharing_service.dart';
import 'background_guardian_service.dart';
import 'battery_service.dart';
import 'services/safety_decision_engine.dart';
import 'screens/emergency_confirmation_screen.dart';
import 'smart_sos_service.dart';
import 'widgets/dashboard_tabs.dart';

/// Premium, production-quality Home Dashboard & 5-Tab Navigation Shell for SheShield AI.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  ShakeDetectorService? _shakeDetector;
  bool _shakeShieldEnabled = true;
  bool _isNavigatingToSos = false;
  int _selectedIndex = 0;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  static const Color primaryPurple = DashboardTokens.primaryPurple;
  static const Color accentRed = DashboardTokens.accentRed;

  @override
  void initState() {
    super.initState();
    _startShakeListener();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    SafeZoneMonitor.instance.addListener(_onServiceUpdate);
    SafeZoneService.instance.addListener(_onServiceUpdate);
    BackgroundGuardianService.instance.addListener(_onServiceUpdate);
    SafetyDecisionEngine.instance.addListener(_onServiceUpdate);
    AIGuardianService.instance.addListener(_onServiceUpdate);
    BatteryService.instance.addListener(_onServiceUpdate);
    SmartSosService.instance.addListener(_onSmartSosEscalation);
    SettingsService.instance.addListener(_onSettingsChanged);

    BackgroundGuardianService.instance.initialize();
    BackgroundGuardianService.instance.checkLaunchShakeTrigger();

    _initializeServices();
  }

  Future<void> _initializeServices() async {
    try {
      await SafeZoneService.instance.getSafeZones();
      if (mounted && SafeZoneService.instance.enabledZones.isNotEmpty) {
        await SafeZoneMonitor.instance.startMonitoring();
      }
      if (_getCurrentUserSafely() != null) {
        await LiveLocationSharingService.instance.cleanupStaleSessions();
      }
    } catch (_) {
      // Safe fallback when Firebase or services are unavailable (e.g. unit tests or offline)
    }
  }

  User? _getCurrentUserSafely() {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  bool _wasBackgroundServiceRunning = false;

  void _onServiceUpdate() {
    if (!mounted) return;
    final bgRunning = BackgroundGuardianService.instance.isRunning;
    if (bgRunning != _wasBackgroundServiceRunning) {
      _wasBackgroundServiceRunning = bgRunning;
      _startShakeListener();
    }
    setState(() {});
  }

  void _onSettingsChanged() {
    if (mounted) {
      _startShakeListener();
      setState(() {});
    }
  }

  void _startShakeListener() {
    _shakeDetector?.stopListening();
    // When native BackgroundGuardianService is active, it handles both foreground
    // and background/locked accelerometer detection so we avoid duplicate listeners.
    if (!_shakeShieldEnabled || BackgroundGuardianService.instance.isRunning) {
      return;
    }

    _shakeDetector = ShakeDetectorService(
      shakeThreshold: SettingsService.instance.shakeThreshold,
      shakeCooldownMs: SettingsService.instance.shakeCooldownMs,
      minSpikes: 2,
      onShakeDetected: (magnitude) {
        if (!mounted || !_shakeShieldEnabled) return;
        _onHighLevelShakeDetected(magnitude: magnitude);
      },
      onShake: () {},
    );
    _shakeDetector?.startListening();
  }

  void _onHighLevelShakeDetected({double? magnitude}) {
    HapticFeedback.heavyImpact();
    BackgroundGuardianService.instance.handleShakeEvent(
      magnitude: magnitude ?? SettingsService.instance.shakeThreshold,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      source: 'foreground_shake_shield',
    );
  }

  void _onSmartSosEscalation() {
    if (!mounted) return;
    final smartSos = SmartSosService.instance;
    if (BackgroundGuardianService.instance.isEmergencyFlowActive) return;
    if (smartSos.shouldEscalate &&
        !smartSos.isAlertDispatchedForIncident &&
        !_isNavigatingToSos) {
      _isNavigatingToSos = true;
      BackgroundGuardianService.instance.markEmergencyFlowOpened();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          BackgroundGuardianService.instance.markEmergencyFlowClosed();
          _isNavigatingToSos = false;
          return;
        }
        final bool isAlreadyConfirmed =
            smartSos.result.message.contains("Emergency confirmed");
        final bool useAutoCountdown =
            SettingsService.instance.isAutoDispatchEnabled;

        final Widget targetScreen = isAlreadyConfirmed
            ? const SosScreen(sendImmediately: true)
            : useAutoCountdown
            ? const SosScreen(triggeredByShake: true)
            : EmergencyConfirmationScreen(
                triggerReason: smartSos.result.message,
                riskScore: smartSos.result.riskScore,
              );

        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => targetScreen),
        ).then((_) {
          _isNavigatingToSos = false;
          BackgroundGuardianService.instance.markEmergencyFlowClosed();
        });
      });
    }
  }

  @override
  void dispose() {
    _shakeDetector?.stopListening();
    _pulseController.dispose();
    SafeZoneMonitor.instance.removeListener(_onServiceUpdate);
    SafeZoneService.instance.removeListener(_onServiceUpdate);
    BackgroundGuardianService.instance.removeListener(_onServiceUpdate);
    SafetyDecisionEngine.instance.removeListener(_onServiceUpdate);
    AIGuardianService.instance.removeListener(_onServiceUpdate);
    BatteryService.instance.removeListener(_onServiceUpdate);
    SmartSosService.instance.removeListener(_onSmartSosEscalation);
    SettingsService.instance.removeListener(_onSettingsChanged);
    super.dispose();
  }

  // ===========================================================================
  // LOGOUT DIALOG
  // ===========================================================================

  void _showLogoutDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E1A2C) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.logout_rounded, color: accentRed),
              SizedBox(width: 8),
              Text("Log Out", style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: const Text("Are you sure you want to log out of SheShield AI?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await BackgroundGuardianService.instance.stop();
                await FirebaseAuth.instance.signOut();
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              },
              child: const Text("Log Out"),
            ),
          ],
        );
      },
    );
  }

  // ===========================================================================
  // MAIN BUILD
  // ===========================================================================

  void _openSosScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SosScreen()),
    );
  }

  void _onShakeShieldToggled(bool enabled) {
    setState(() {
      _shakeShieldEnabled = enabled;
      _startShakeListener();
    });
  }

  void _onSelectTab(int index) {
    if (_selectedIndex == index) return;
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = _getCurrentUserSafely();
    final userName = user?.displayName ?? user?.email?.split('@').first ?? 'User';

    final bgColor = DashboardTokens.bgColor(isDark);
    final navBgColor = isDark ? const Color(0xFF161324) : Colors.white;

    final Widget activeTab = switch (_selectedIndex) {
      0 => DashboardHomeTab(
          key: const ValueKey('tab_home'),
          userName: userName,
          pulseAnimation: _pulseAnimation,
          shakeShieldEnabled: _shakeShieldEnabled,
          onShakeShieldChanged: _onShakeShieldToggled,
          onSelectTab: _onSelectTab,
          onOpenSos: _openSosScreen,
        ),
      1 => DashboardProtectionTab(
          key: const ValueKey('tab_protection'),
          shakeShieldEnabled: _shakeShieldEnabled,
          onShakeShieldChanged: _onShakeShieldToggled,
        ),
      2 => const DashboardLocationTab(
          key: ValueKey('tab_location'),
        ),
      3 => DashboardAssistanceTab(
          key: const ValueKey('tab_assistance'),
          onOpenSos: _openSosScreen,
        ),
      _ => DashboardProfileTab(
          key: const ValueKey('tab_profile'),
          user: user,
          userName: userName,
          onLogout: () => _showLogoutDialog(context),
        ),
    };

    return Scaffold(
      backgroundColor: bgColor,
      appBar: _buildAppBar(context, isDark),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: child,
            );
          },
          child: activeTab,
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: navBgColor,
          border: Border(
            top: BorderSide(color: DashboardTokens.borderColor(isDark)),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _onSelectTab,
          backgroundColor: navBgColor,
          surfaceTintColor: Colors.transparent,
          indicatorColor: primaryPurple.withValues(alpha: 0.14),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          height: 68,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: primaryPurple),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.shield_outlined),
              selectedIcon: Icon(Icons.shield_rounded, color: primaryPurple),
              label: 'Protection',
            ),
            NavigationDestination(
              icon: Icon(Icons.location_on_outlined),
              selectedIcon: Icon(Icons.location_on_rounded, color: primaryPurple),
              label: 'Location',
            ),
            NavigationDestination(
              icon: Icon(Icons.support_agent_outlined),
              selectedIcon: Icon(Icons.support_agent_rounded, color: primaryPurple),
              label: 'Assistance',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded, color: primaryPurple),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // APP BAR
  // ===========================================================================

  PreferredSizeWidget _buildAppBar(BuildContext context, bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF161324) : primaryPurple,
      foregroundColor: Colors.white,
      elevation: 0,
      titleSpacing: 16,
      title: const Row(
        children: [
          Icon(Icons.shield_rounded, size: 22, color: Colors.white),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'SheShield AI',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                letterSpacing: 0.3,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: accentRed,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            onPressed: _openSosScreen,
            icon: const Icon(Icons.emergency_rounded, size: 15),
            label: const Text(
              'SOS',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.timeline_rounded, color: Colors.white),
          tooltip: 'Safety Timeline',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SafetyHistoryScreen()),
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.settings_rounded, color: Colors.white),
          tooltip: 'Settings',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            );
          },
        ),
      ],
    );
  }
}
