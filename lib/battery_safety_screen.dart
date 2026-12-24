import 'package:flutter/material.dart';
import 'battery_service.dart';

class BatterySafetyScreen extends StatelessWidget {
  const BatterySafetyScreen({super.key});

  static const Color _purple = Color(0xFF6C3EF4);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Battery-Aware Safety Mode'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      body: ListenableBuilder(
        listenable: BatteryService.instance,
        builder: (context, _) {
          final battery = BatteryService.instance;
          final mode = battery.currentMode;
          final isDark = Theme.of(context).brightness == Brightness.dark;

          final Color modeColor;
          switch (mode) {
            case BatteryMode.normal:
              modeColor = const Color(0xFF34C759);
              break;
            case BatteryMode.batterySaving:
              modeColor = const Color(0xFFFF9500);
              break;
            case BatteryMode.critical:
              modeColor = const Color(0xFFFF6B00);
              break;
            case BatteryMode.emergency:
              modeColor = const Color(0xFFFF3B30);
              break;
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Battery Status Overview Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: modeColor.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: modeColor.withValues(alpha: 0.08),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: modeColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            battery.isCharging
                                ? Icons.battery_charging_full_rounded
                                : battery.batteryLevel <= 20
                                    ? Icons.battery_alert_rounded
                                    : Icons.battery_std_rounded,
                            color: modeColor,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${battery.batteryLevel}% ${battery.isCharging ? "(Charging)" : ""}',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: modeColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Mode: ${mode.label}',
                                  style: TextStyle(
                                    color: modeColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),

                    // User Control Toggle
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: _purple,
                      title: const Text(
                        'Enable Battery-Aware Safety',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      subtitle: const Text(
                        'Intelligently reduces background location battery consumption when battery is low.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      value: battery.isEnabled,
                      onChanged: (value) {
                        battery.setBatteryAwareEnabled(value);
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Active Optimization Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.grey.withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.tune_rounded, color: _purple),
                        const SizedBox(width: 10),
                        Text(
                          'Current Resource Optimization',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      battery.activeOptimizationText,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Guaranteed Safety Features List
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF34C759).withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.verified_user_rounded, color: Color(0xFF34C759)),
                        SizedBox(width: 10),
                        Text(
                          'Always Protected (Never Disabled)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF34C759),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _protectedFeatureRow(
                      icon: Icons.emergency_rounded,
                      title: 'Emergency SOS & 112 Dialer',
                      subtitle: 'SOS trigger overrides battery saving to 100% precision.',
                    ),
                    const SizedBox(height: 10),
                    _protectedFeatureRow(
                      icon: Icons.psychology_rounded,
                      title: 'AI Risk Engine & Smart SOS',
                      subtitle: 'Multi-signal risk evaluation operates continuously.',
                    ),
                    const SizedBox(height: 10),
                    _protectedFeatureRow(
                      icon: Icons.shield_moon_rounded,
                      title: 'Safe Zone Entry/Exit Logic',
                      subtitle: '3-reading exit & 2-reading entry rules preserved.',
                    ),
                    const SizedBox(height: 10),
                    _protectedFeatureRow(
                      icon: Icons.security_rounded,
                      title: 'Background Guardian',
                      subtitle: 'User-enabled foreground protection stays active.',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Info note
              Text(
                'Battery optimization reduces non-critical location activity when battery is low. Emergency SOS and critical safety monitoring remain fully available.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  height: 1.4,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _protectedFeatureRow({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF34C759)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
