import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'safe_zone_model.dart';
import 'safe_zone_service.dart';
import 'safe_zone_monitor.dart';
import 'safety_history_service.dart';
import 'safety_event_model.dart';

/// Premium Material 3 screen for managing Safe Zones.
///
/// Allows users to:
/// - View all configured safe zones
/// - Add new safe zones (with current location or manual entry)
/// - Edit existing zones
/// - Delete zones
/// - Enable/Disable zones
/// - Select radius from predefined options
class SafeZoneScreen extends StatefulWidget {
  const SafeZoneScreen({super.key});

  @override
  State<SafeZoneScreen> createState() => _SafeZoneScreenState();
}

class _SafeZoneScreenState extends State<SafeZoneScreen> {
  // SheShield AI brand colors.
  static const Color _primaryPurple = Color(0xFF6C3EF4);
  static const Color _safeGreen = Color(0xFF34C759);
  static const Color _warningRed = Color(0xFFFF3B30);

  @override
  void initState() {
    super.initState();
    SafeZoneService.instance.addListener(_onServiceUpdate);
    SafeZoneMonitor.instance.addListener(_onServiceUpdate);
    SafeZoneService.instance.getSafeZones();
  }

  @override
  void dispose() {
    SafeZoneService.instance.removeListener(_onServiceUpdate);
    SafeZoneMonitor.instance.removeListener(_onServiceUpdate);
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final zones = SafeZoneService.instance.zones;
    final isLoading = SafeZoneService.instance.isLoading;
    final monitorSnapshot = SafeZoneMonitor.instance.snapshot;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF5F3FF),
      appBar: AppBar(
        backgroundColor: _primaryPurple,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          'Safe Zones',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => SafeZoneService.instance.getSafeZones(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddZoneDialog(context),
        backgroundColor: _primaryPurple,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_location_alt_rounded),
        label: const Text(
          'Add Safe Zone',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: _primaryPurple,
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              child: Column(
                children: [
                  // Monitor Status Card
                  _buildMonitorStatusCard(isDark, monitorSnapshot),

                  const SizedBox(height: 16),

                  // Zone List
                  if (zones.isEmpty)
                    _buildEmptyState(isDark)
                  else
                    ...zones.map(
                      (zone) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildZoneCard(context, zone, isDark),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  // ---------------------------------------------------------------------------
  // MONITOR STATUS CARD
  // ---------------------------------------------------------------------------

  Widget _buildMonitorStatusCard(
    bool isDark,
    SafeZoneSnapshot monitorSnapshot,
  ) {
    final isMonitoring = SafeZoneMonitor.instance.isMonitoring;
    final state = monitorSnapshot.state;

    Color statusColor;
    IconData statusIcon;
    String statusTitle;
    String statusSubtitle;

    switch (state) {
      case SafeZoneState.inside:
        statusColor = _safeGreen;
        statusIcon = Icons.verified_user_rounded;
        statusTitle = 'Inside Safe Zone';
        statusSubtitle = monitorSnapshot.activeZoneName != null
            ? 'You are inside "${monitorSnapshot.activeZoneName}"'
            : 'You are inside your safe zone.';
        break;
      case SafeZoneState.outside:
        statusColor = _warningRed;
        statusIcon = Icons.warning_amber_rounded;
        statusTitle = 'Outside Safe Zone';
        statusSubtitle =
            'SheShield AI is monitoring your safety.';
        break;
      case SafeZoneState.unknown:
        statusColor = isDark ? Colors.grey.shade400 : Colors.grey.shade600;
        statusIcon = Icons.gps_not_fixed_rounded;
        statusTitle = isMonitoring ? 'Calibrating...' : 'Monitoring Off';
        statusSubtitle = isMonitoring
            ? 'Acquiring location data...'
            : 'Enable safe zones and start monitoring.';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            statusColor.withValues(alpha: isDark ? 0.25 : 0.12),
            statusColor.withValues(alpha: isDark ? 0.08 : 0.04),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.3),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(statusIcon, color: statusColor, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  statusSubtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
          // Monitoring toggle
          Switch(
            value: isMonitoring,
            activeThumbColor: _safeGreen,
            onChanged: (value) {
              if (value) {
                SafeZoneMonitor.instance.startMonitoring();
              } else {
                SafeZoneMonitor.instance.stopMonitoring();
              }
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // EMPTY STATE
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 30),
      child: Column(
        children: [
          Icon(
            Icons.add_location_alt_rounded,
            size: 64,
            color: _primaryPurple.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(
            'No Safe Zones Yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add your trusted locations like Home, College, or Workplace '
            'to enable safe zone monitoring.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white54 : Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ZONE CARD
  // ---------------------------------------------------------------------------

  Widget _buildZoneCard(
    BuildContext context,
    SafeZone zone,
    bool isDark,
  ) {
    final isEnabled = zone.isEnabled;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isEnabled
              ? _safeGreen.withValues(alpha: 0.4)
              : (isDark ? Colors.grey.shade700 : Colors.grey.shade300),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isEnabled ? _safeGreen : Colors.grey)
                .withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showEditZoneDialog(context, zone),
          onLongPress: () => _showDeleteConfirmation(context, zone),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Zone Emoji
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _primaryPurple.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(
                      zone.emoji,
                      style: const TextStyle(fontSize: 24),
                    ),
                  ),
                ),
                const SizedBox(width: 14),

                // Zone Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        zone.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        zone.radiusLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white54 : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),

                // Status & Toggle
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isEnabled ? _safeGreen : Colors.grey,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isEnabled ? 'Enabled' : 'Disabled',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isEnabled ? _safeGreen : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 28,
                      child: Switch(
                        value: isEnabled,
                        activeThumbColor: _safeGreen,
                        materialTapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                        onChanged: (value) async {
                          if (zone.id == null) return;
                          final updated = value
                              ? await SafeZoneService.instance
                                  .enableSafeZone(zone.id!)
                              : await SafeZoneService.instance
                                  .disableSafeZone(zone.id!);

                          if (!updated) return;

                          if (SafeZoneService.instance.enabledZones.isEmpty) {
                            SafeZoneMonitor.instance.stopMonitoring();
                          } else if (!SafeZoneMonitor.instance.isMonitoring) {
                            SafeZoneMonitor.instance.startMonitoring();
                          }

                          if (value) {
                            SafetyHistoryService.instance.addEvent(
                              eventType: SafetyEventType.safeZoneEnabled,
                              title: 'Safe Zone Enabled',
                              description:
                                  'Safe zone "${zone.name}" was enabled.',
                            );
                          } else {
                            SafetyHistoryService.instance.addEvent(
                              eventType: SafetyEventType.safeZoneDisabled,
                              title: 'Safe Zone Disabled',
                              description:
                                  'Safe zone "${zone.name}" was disabled.',
                            );
                          }
                        },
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

  // ---------------------------------------------------------------------------
  // ADD ZONE DIALOG
  // ---------------------------------------------------------------------------

  void _showAddZoneDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameController = TextEditingController();
    final latitudeController = TextEditingController();
    final longitudeController = TextEditingController();
    double selectedRadius = 300.0;
    bool useCurrentLocation = true;
    bool isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (statefulContext, setSheetState) {
            return Container(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(statefulContext).viewInsets.bottom + 20,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Title
                  const Text(
                    '📍 Add Safe Zone',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create a trusted location for safety monitoring.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Name Field
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      labelText: 'Zone Name',
                      hintText: 'e.g., Home, College, Office',
                      prefixIcon: const Icon(Icons.label_rounded),
                      filled: true,
                      fillColor: isDark
                          ? Colors.grey.shade900
                          : Colors.grey.shade50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: _primaryPurple,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Location Option
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.grey.shade900
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.my_location_rounded,
                          color: _primaryPurple,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Use Current Location',
                            style: TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Switch(
                          value: useCurrentLocation,
                          activeThumbColor: _primaryPurple,
                          onChanged: (v) {
                            setSheetState(() {
                              useCurrentLocation = v;
                            });
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  if (!useCurrentLocation) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: latitudeController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Latitude',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: longitudeController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Longitude',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Radius Selection
                  Text(
                    'Radius',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: safeZoneRadiusOptions.map((radius) {
                      final isSelected = selectedRadius == radius;
                      return ChoiceChip(
                        label: Text(
                          radius >= 1000
                              ? '${(radius / 1000).toStringAsFixed(1)} km'
                              : '${radius.toInt()} m',
                        ),
                        selected: isSelected,
                        selectedColor:
                            _primaryPurple.withValues(alpha: 0.2),
                        labelStyle: TextStyle(
                          color: isSelected ? _primaryPurple : null,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        side: BorderSide(
                          color: isSelected
                              ? _primaryPurple
                              : Colors.grey.shade400,
                        ),
                        onSelected: (selected) {
                          setSheetState(() {
                            selectedRadius = radius;
                          });
                        },
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 24),

                  // Save Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryPurple,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 2,
                      ),
                      onPressed: isLoading
                          ? null
                          : () async {
                              final name =
                                  nameController.text.trim();
                              if (name.isEmpty) {
                                ScaffoldMessenger.of(
                                  bottomSheetContext,
                                ).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Please enter a zone name.',
                                    ),
                                  ),
                                );
                                return;
                              }

                              setSheetState(() {
                                isLoading = true;
                              });

                              double lat = 0;
                              double lng = 0;

                              if (useCurrentLocation) {
                                try {
                                  final position =
                                      await Geolocator
                                          .getCurrentPosition(
                                    locationSettings:
                                        const LocationSettings(
                                      accuracy:
                                          LocationAccuracy.high,
                                    ),
                                  );
                                  lat = position.latitude;
                                  lng = position.longitude;
                                } catch (e) {
                                  if (bottomSheetContext.mounted) {
                                    ScaffoldMessenger.of(
                                      bottomSheetContext,
                                    ).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Could not get location: $e',
                                        ),
                                      ),
                                    );
                                  }
                                  setSheetState(() {
                                    isLoading = false;
                                  });
                                  return;
                                }
                              } else {
                                final parsedLatitude = double.tryParse(
                                  latitudeController.text.trim(),
                                );
                                final parsedLongitude = double.tryParse(
                                  longitudeController.text.trim(),
                                );
                                if (parsedLatitude == null ||
                                    parsedLongitude == null ||
                                    parsedLatitude < -90 ||
                                    parsedLatitude > 90 ||
                                    parsedLongitude < -180 ||
                                    parsedLongitude > 180) {
                                  if (bottomSheetContext.mounted) {
                                    ScaffoldMessenger.of(
                                      bottomSheetContext,
                                    ).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Enter valid latitude and longitude.',
                                        ),
                                      ),
                                    );
                                  }
                                  setSheetState(() {
                                    isLoading = false;
                                  });
                                  return;
                                }
                                lat = parsedLatitude;
                                lng = parsedLongitude;
                              }

                              final result =
                                  await SafeZoneService.instance
                                      .createSafeZone(
                                name: name,
                                latitude: lat,
                                longitude: lng,
                                radiusInMeters: selectedRadius,
                              );

                              if (result != null) {
                                // Record creation event.
                                SafetyHistoryService.instance
                                    .addEvent(
                                  eventType:
                                      SafetyEventType
                                          .safeZoneCreated,
                                  title: 'Safe Zone Created',
                                  description:
                                      'Safe zone "$name" created '
                                      'with ${selectedRadius.toInt()}m radius.',
                                );
                              }

                              setSheetState(() {
                                isLoading = false;
                              });

                              if (result == null) {
                                if (bottomSheetContext.mounted) {
                                  ScaffoldMessenger.of(bottomSheetContext)
                                      .showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not save Safe Zone. Check your connection and try again.',
                                      ),
                                    ),
                                  );
                                }
                                return;
                              }

                              if (bottomSheetContext.mounted) {
                                Navigator.pop(bottomSheetContext);
                              }

                              // Auto-start monitoring if not already active.
                              if (!SafeZoneMonitor.instance.isMonitoring) {
                                SafeZoneMonitor.instance
                                    .startMonitoring();
                              }
                            },
                      icon: isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_rounded),
                      label: Text(
                        isLoading ? 'Saving...' : 'Save Safe Zone',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // EDIT ZONE DIALOG
  // ---------------------------------------------------------------------------

  void _showEditZoneDialog(BuildContext context, SafeZone zone) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameController = TextEditingController(text: zone.name);
    double selectedRadius = zone.radiusInMeters;
    bool isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (statefulContext, setSheetState) {
            return Container(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(statefulContext).viewInsets.bottom + 20,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    '✏️ Edit ${zone.name}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Name Field
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      labelText: 'Zone Name',
                      prefixIcon: const Icon(Icons.label_rounded),
                      filled: true,
                      fillColor: isDark
                          ? Colors.grey.shade900
                          : Colors.grey.shade50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: _primaryPurple,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Radius Selection
                  Text(
                    'Radius',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: safeZoneRadiusOptions.map((radius) {
                      final isSelected = selectedRadius == radius;
                      return ChoiceChip(
                        label: Text(
                          radius >= 1000
                              ? '${(radius / 1000).toStringAsFixed(1)} km'
                              : '${radius.toInt()} m',
                        ),
                        selected: isSelected,
                        selectedColor:
                            _primaryPurple.withValues(alpha: 0.2),
                        labelStyle: TextStyle(
                          color: isSelected ? _primaryPurple : null,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        side: BorderSide(
                          color: isSelected
                              ? _primaryPurple
                              : Colors.grey.shade400,
                        ),
                        onSelected: (selected) {
                          setSheetState(() {
                            selectedRadius = radius;
                          });
                        },
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 24),

                  // Save Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryPurple,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 2,
                      ),
                      onPressed: isLoading
                          ? null
                          : () async {
                              final name =
                                  nameController.text.trim();
                              if (name.isEmpty || zone.id == null) {
                                return;
                              }

                              setSheetState(() {
                                isLoading = true;
                              });

                              final updated = await SafeZoneService.instance
                                  .updateSafeZone(
                                zoneId: zone.id!,
                                name: name,
                                radiusInMeters: selectedRadius,
                              );

                              setSheetState(() {
                                isLoading = false;
                              });

                              if (!updated) {
                                if (bottomSheetContext.mounted) {
                                  ScaffoldMessenger.of(bottomSheetContext)
                                      .showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not update Safe Zone. Check your connection and try again.',
                                      ),
                                    ),
                                  );
                                }
                                return;
                              }

                              if (bottomSheetContext.mounted) {
                                Navigator.pop(bottomSheetContext);
                              }
                            },
                      icon: isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_rounded),
                      label: Text(
                        isLoading ? 'Saving...' : 'Save Changes',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // DELETE CONFIRMATION
  // ---------------------------------------------------------------------------

  void _showDeleteConfirmation(BuildContext context, SafeZone zone) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Delete Safe Zone',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'Are you sure you want to delete "${zone.name}"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.grey),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _warningRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(dialogContext);
                if (zone.id != null) {
                  final deleted = await SafeZoneService.instance
                      .deleteSafeZone(zone.id!);
                  if (deleted &&
                      SafeZoneService.instance.enabledZones.isEmpty) {
                    SafeZoneMonitor.instance.stopMonitoring();
                  }
                }
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }
}
