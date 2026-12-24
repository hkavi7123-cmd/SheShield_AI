import 'dart:async';

import 'package:flutter/material.dart';

import 'emergency_contact.dart';
import 'emergency_contact_screen.dart';
import 'live_location_sharing_service.dart';
import 'battery_service.dart';

/// Premium Material 3 screen for Trusted Contacts Live Location Sharing.
///
/// Allows users to:
/// - View and select trusted contacts for sharing
/// - Start / Stop live location sharing
/// - Monitor session status, duration, and last update
/// - See current GPS coordinates and address
class LiveLocationSharingScreen extends StatefulWidget {
  const LiveLocationSharingScreen({super.key});

  @override
  State<LiveLocationSharingScreen> createState() =>
      _LiveLocationSharingScreenState();
}

class _LiveLocationSharingScreenState extends State<LiveLocationSharingScreen> {
  // ---------------------------------------------------------------------------
  // CONSTANTS
  // ---------------------------------------------------------------------------

  static const Color _primaryPurple = Color(0xFF6C3EF4);
  static const Color _activeGreen = Color(0xFF34C759);
  static const Color _stopRed = Color(0xFFFF3B30);
  static const Color _warningAmber = Color(0xFFFF9500);

  // ---------------------------------------------------------------------------
  // STATE
  // ---------------------------------------------------------------------------

  List<EmergencyContact> _allContacts = [];
  final Set<String> _selectedContactIds = {};
  bool _isLoadingContacts = true;
  Timer? _uiRefreshTimer;

  // ---------------------------------------------------------------------------
  // LIFECYCLE
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    LiveLocationSharingService.instance.addListener(_onServiceUpdate);
    _loadContacts();
    _startUiRefreshTimer();
  }

  @override
  void dispose() {
    _uiRefreshTimer?.cancel();
    LiveLocationSharingService.instance.removeListener(_onServiceUpdate);
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  /// Refreshes UI every second to update session duration and last-update text.
  void _startUiRefreshTimer() {
    _uiRefreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && LiveLocationSharingService.instance.isSharing) {
        setState(() {});
      }
    });
  }

  // ---------------------------------------------------------------------------
  // LOAD CONTACTS
  // ---------------------------------------------------------------------------

  Future<void> _loadContacts() async {
    setState(() => _isLoadingContacts = true);

    final contacts = await LiveLocationSharingService.instance.loadContacts();

    if (!mounted) return;

    setState(() {
      _allContacts = contacts;
      _isLoadingContacts = false;

      // If sharing is active, pre-select those contacts.
      final snapshot = LiveLocationSharingService.instance.snapshot;
      if (snapshot.isActive) {
        _selectedContactIds.clear();
        for (final c in snapshot.selectedContacts) {
          _selectedContactIds.add(c.id);
        }
      } else if (_allContacts.isNotEmpty && _selectedContactIds.isEmpty) {
        // Auto-select primary contacts or first contact.
        final primaryContacts = _allContacts
            .where((c) => c.isPrimary)
            .take(LiveLocationSharingService.maxSelectedContacts)
            .toList();
        if (primaryContacts.isNotEmpty) {
          for (final c in primaryContacts) {
            _selectedContactIds.add(c.id);
          }
        } else {
          _selectedContactIds.add(_allContacts.first.id);
        }
      }
    });
  }

  // ---------------------------------------------------------------------------
  // ACTIONS
  // ---------------------------------------------------------------------------

  Future<void> _startSharing() async {
    final selectedContacts = _allContacts
        .where((c) => _selectedContactIds.contains(c.id))
        .toList();

    if (selectedContacts.isEmpty) {
      _showSnackBar(
        'Please select at least one contact.',
        color: _warningAmber,
      );
      return;
    }
    if (selectedContacts.length >
        LiveLocationSharingService.maxSelectedContacts) {
      _showSnackBar(
        'Choose no more than '
        '${LiveLocationSharingService.maxSelectedContacts} contacts.',
        color: _warningAmber,
      );
      return;
    }

    final consent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Start Live Location Sharing?'),
        content: const Text(
          'Your location will be continuously shared during this session and '
          'stored in Firebase. The selected contacts will receive a one-time '
          'SMS notification. You can stop sharing manually at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;

    final success = await LiveLocationSharingService.instance.startSharing(
      contacts: selectedContacts,
    );

    if (!mounted) return;

    if (success) {
      _showSnackBar('📍 Live location sharing started!', color: _activeGreen);
    } else {
      final error = LiveLocationSharingService.instance.snapshot.errorMessage;
      _showSnackBar(error ?? 'Failed to start sharing.', color: _stopRed);
    }
  }

  Future<void> _stopSharing() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Stop Sharing?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Your trusted contacts will no longer receive '
          'your live location updates.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _stopRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Stop Sharing'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final success = await LiveLocationSharingService.instance.stopSharing();

    if (mounted) {
      _showSnackBar(
        success
            ? 'Live location sharing stopped.'
            : LiveLocationSharingService.instance.snapshot.errorMessage ??
                  'Could not confirm that sharing stopped.',
        color: success ? Colors.grey.shade700 : _stopRed,
      );
    }
  }

  void _showSnackBar(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: color ?? _primaryPurple,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final snapshot = LiveLocationSharingService.instance.snapshot;
    final isActive = snapshot.isActive;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF121212)
          : const Color(0xFFF5F3FF),
      appBar: AppBar(
        backgroundColor: _primaryPurple,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          'Live Location Sharing',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // =================================================================
            // SHARING STATUS BANNER
            // =================================================================
            _buildStatusBanner(snapshot, isDark),

            if (BatteryService.instance.batteryLevel <= 30 &&
                !BatteryService.instance.isCharging) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.shade700, width: 1),
                ),
                child: Row(
                  children: [
                    Icon(Icons.battery_alert_rounded, color: Colors.amber.shade800, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '⚡ Low Battery (${BatteryService.instance.batteryLevel}%): Live location sharing consumes continuous power. Connect to a charger if possible.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),

            // =================================================================
            // CURRENT LOCATION CARD
            // =================================================================
            if (isActive) ...[
              _buildLocationCard(snapshot, isDark),
              const SizedBox(height: 14),
            ],

            // =================================================================
            // TRUSTED CONTACTS SELECTION
            // =================================================================
            _buildContactsSection(snapshot, isDark),

            const SizedBox(height: 18),

            // =================================================================
            // START / STOP BUTTON
            // =================================================================
            _buildActionButton(snapshot),

            const SizedBox(height: 14),

            // =================================================================
            // ERROR MESSAGE
            // =================================================================
            if (snapshot.errorMessage != null)
              _buildErrorCard(snapshot.errorMessage!, isDark),

            // =================================================================
            // PRIVACY NOTICE
            // =================================================================
            const SizedBox(height: 10),
            _buildPrivacyNotice(isDark),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // STATUS BANNER
  // ---------------------------------------------------------------------------

  Widget _buildStatusBanner(LiveSharingSnapshot snapshot, bool isDark) {
    final isActive = snapshot.isActive;
    final isStarting = snapshot.status == LiveSharingStatus.starting;
    final isStopping = snapshot.status == LiveSharingStatus.stopping;

    Color bannerColor;
    IconData bannerIcon;
    String bannerTitle;
    String bannerSubtitle;

    if (isActive) {
      bannerColor = _activeGreen;
      bannerIcon = Icons.share_location_rounded;
      bannerTitle = '📡 Sharing Active';
      bannerSubtitle =
          'Session: ${snapshot.sessionDurationText}  •  '
          'Last update: ${snapshot.lastUpdateAgoText}';
    } else if (isStarting) {
      bannerColor = _warningAmber;
      bannerIcon = Icons.hourglass_top_rounded;
      bannerTitle = '⏳ Starting...';
      bannerSubtitle = 'Acquiring GPS and creating session...';
    } else if (isStopping) {
      bannerColor = Colors.grey;
      bannerIcon = Icons.stop_circle_rounded;
      bannerTitle = '⏹ Stopping...';
      bannerSubtitle = 'Ending session...';
    } else if (snapshot.status == LiveSharingStatus.error &&
        snapshot.sessionId != null) {
      bannerColor = _stopRed;
      bannerIcon = Icons.sync_problem_rounded;
      bannerTitle = 'Session needs attention';
      bannerSubtitle = 'Location tracking is stopped on this device. '
          'Confirm the Firebase session has ended.';
    } else if (snapshot.status == LiveSharingStatus.error) {
      bannerColor = _stopRed;
      bannerIcon = Icons.error_outline_rounded;
      bannerTitle = 'Sharing not active';
      bannerSubtitle = 'Resolve the issue below before starting.';
    } else {
      bannerColor = _primaryPurple;
      bannerIcon = Icons.share_location_rounded;
      bannerTitle = '📍 Live Location Sharing';
      bannerSubtitle = 'Share your live GPS location with trusted contacts.';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isActive
              ? [
                  _activeGreen.withValues(alpha: 0.15),
                  _activeGreen.withValues(alpha: 0.05),
                ]
              : [
                  bannerColor.withValues(alpha: 0.12),
                  bannerColor.withValues(alpha: 0.04),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: bannerColor.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: bannerColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: isStarting || isStopping
                ? SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: bannerColor,
                    ),
                  )
                : Icon(bannerIcon, color: bannerColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bannerTitle,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  bannerSubtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
          if (isActive)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _activeGreen.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _activeGreen.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: _activeGreen,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text(
                    'LIVE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _activeGreen,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // LOCATION CARD
  // ---------------------------------------------------------------------------

  Widget _buildLocationCard(LiveSharingSnapshot snapshot, bool isDark) {
    final lat = snapshot.latitude?.toStringAsFixed(6) ?? '—';
    final lng = snapshot.longitude?.toStringAsFixed(6) ?? '—';
    final address = snapshot.address ?? 'Acquiring address...';
    final speed = snapshot.speedKmh.toStringAsFixed(1);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.my_location_rounded, color: _primaryPurple, size: 20),
              const SizedBox(width: 8),
              Text(
                'Current Location',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Coordinates row
          Row(children: [_buildLocationChip('📍', '$lat, $lng', isDark)]),

          const SizedBox(height: 8),

          // Address
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🏠 ', style: TextStyle(fontSize: 13)),
              Expanded(
                child: Text(
                  address,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Speed
          Row(
            children: [
              const Text('🚗 ', style: TextStyle(fontSize: 13)),
              Text(
                'Speed: $speed km/h',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationChip(String emoji, String text, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _primaryPurple.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CONTACTS SECTION
  // ---------------------------------------------------------------------------

  Widget _buildContactsSection(LiveSharingSnapshot snapshot, bool isDark) {
    final isActive = snapshot.isActive || snapshot.sessionId != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Icon(Icons.people_alt_rounded, color: _primaryPurple, size: 20),
              const SizedBox(width: 8),
              Text(
                'Trusted Contacts',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                  letterSpacing: 0.3,
                ),
              ),
              const Spacer(),
              if (!isActive)
                Text(
                  '${_selectedContactIds.length}/'
                  '${LiveLocationSharingService.maxSelectedContacts} selected',
                  style: TextStyle(
                    fontSize: 12,
                    color: _primaryPurple,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),

          if (_isLoadingContacts)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _primaryPurple,
                ),
              ),
            )
          else if (_allContacts.isEmpty)
            _buildNoContactsMessage(isDark)
          else
            ..._allContacts.map(
              (contact) => _buildContactTile(contact, isDark, isActive),
            ),
        ],
      ),
    );
  }

  Widget _buildNoContactsMessage(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: _warningAmber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _warningAmber.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Icon(Icons.person_add_alt_1_rounded, color: _warningAmber, size: 36),
          const SizedBox(height: 10),
          Text(
            'No Emergency Contacts',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Add trusted contacts to start sharing your live location.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryPurple,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const EmergencyContactScreen(),
                ),
              );
              _loadContacts();
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text(
              'Add Contacts',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactTile(
    EmergencyContact contact,
    bool isDark,
    bool isActive,
  ) {
    final isSelected = _selectedContactIds.contains(contact.id);

    // Relationship emoji
    String relEmoji;
    switch (contact.relationship.toLowerCase()) {
      case 'family':
      case 'parent / guardian':
        relEmoji = '👨‍👩‍👧';
        break;
      case 'partner / spouse':
        relEmoji = '❤️';
        break;
      case 'friend':
        relEmoji = '🤝';
        break;
      case 'police / authority':
        relEmoji = '👮';
        break;
      case 'doctor / hospital':
        relEmoji = '🏥';
        break;
      default:
        relEmoji = '👤';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: isActive
            ? null
            : () {
                setState(() {
                  if (isSelected) {
                    _selectedContactIds.remove(contact.id);
                  } else if (_selectedContactIds.length >=
                      LiveLocationSharingService.maxSelectedContacts) {
                    _showSnackBar(
                      'You can select up to '
                      '${LiveLocationSharingService.maxSelectedContacts} contacts.',
                      color: _warningAmber,
                    );
                  } else {
                    _selectedContactIds.add(contact.id);
                  }
                });
              },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? _primaryPurple.withValues(alpha: isDark ? 0.15 : 0.06)
                : (isDark ? const Color(0xFF2A2A2A) : Colors.grey.shade50),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? _primaryPurple.withValues(alpha: 0.4)
                  : (isDark ? Colors.grey.shade800 : Colors.grey.shade200),
            ),
          ),
          child: Row(
            children: [
              // Checkbox
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: isSelected ? _primaryPurple : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected ? _primaryPurple : Colors.grey.shade400,
                    width: 1.5,
                  ),
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),

              const SizedBox(width: 12),

              // Contact info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(relEmoji, style: const TextStyle(fontSize: 13)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            contact.name,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (contact.isPrimary) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _primaryPurple.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Primary',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: _primaryPurple,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${contact.phone}  •  ${contact.relationship}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? Colors.grey.shade500
                            : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ACTION BUTTON
  // ---------------------------------------------------------------------------

  Widget _buildActionButton(LiveSharingSnapshot snapshot) {
    final isActive = snapshot.isActive;
    final isStarting = snapshot.status == LiveSharingStatus.starting;
    final isStopping = snapshot.status == LiveSharingStatus.stopping;

    if (isActive || snapshot.sessionId != null) {
      // STOP button
      return SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _stopRed,
            foregroundColor: Colors.white,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _stopSharing,
          icon: const Icon(Icons.stop_circle_rounded, size: 24),
          label: Text(
            snapshot.status == LiveSharingStatus.error
                ? 'Retry Ending Session'
                : 'Stop Sharing',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
      );
    }

    // START button
    final bool canStart =
        _selectedContactIds.isNotEmpty &&
        !isStarting &&
        !isStopping &&
        _allContacts.isNotEmpty;

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: canStart ? _primaryPurple : Colors.grey.shade400,
          foregroundColor: Colors.white,
          elevation: canStart ? 4 : 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: canStart ? _startSharing : null,
        icon: isStarting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.share_location_rounded, size: 24),
        label: Text(
          isStarting ? 'Starting...' : 'Start Live Sharing',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ERROR CARD
  // ---------------------------------------------------------------------------

  Widget _buildErrorCard(String error, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _stopRed.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _stopRed.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: _stopRed, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              error,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.red.shade300 : _stopRed,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PRIVACY NOTICE
  // ---------------------------------------------------------------------------

  Widget _buildPrivacyNotice(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey.shade900 : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            color: Colors.grey.shade600,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your location is shared only with your selected trusted '
              'contacts and stored securely in your personal Firebase '
              'account. Phone numbers are never uploaded.',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.grey.shade600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
