import 'package:flutter/material.dart';

import 'safety_event_model.dart';
import 'safety_history_service.dart';

/// Premium Safety Timeline screen backed by Firestore.
///
/// Displays the user's chronological history of AI-detected safety events,
/// risk-level changes, Safe Zone events, and SOS actions.
///
/// Supports both light and dark themes using Material 3 conventions.
class SafetyHistoryScreen extends StatefulWidget {
  const SafetyHistoryScreen({super.key});

  @override
  State<SafetyHistoryScreen> createState() => _SafetyHistoryScreenState();
}

class _SafetyHistoryScreenState extends State<SafetyHistoryScreen> {
  // -------------------------------------------------------------------------
  // DESIGN CONSTANTS
  // -------------------------------------------------------------------------

  static const Color _purple = Color(0xFF6C3EF4);
  static const Color _emergencyRed = Color(0xFFFF3B30);
  static const Color _safeGreen = Color(0xFF34C759);
  static const Color _warningAmber = Color(0xFFFF9500);
  static const Color _prepareOrange = Color(0xFFFF6B00);

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  // -------------------------------------------------------------------------
  // LIFECYCLE
  // -------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();

    SafetyHistoryService.instance.addListener(_onHistoryChanged);

    _loadEvents();
  }

  @override
  void dispose() {
    SafetyHistoryService.instance.removeListener(_onHistoryChanged);

    super.dispose();
  }

  void _onHistoryChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadEvents() async {
    await SafetyHistoryService.instance.getRecentEvents();
  }

  // -------------------------------------------------------------------------
  // THEME HELPERS
  // -------------------------------------------------------------------------

  bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  Color _bgColor(BuildContext context) =>
      _isDark(context) ? const Color(0xFF121212) : const Color(0xFFF5F3FF);

  Color _cardColor(BuildContext context) =>
      _isDark(context) ? const Color(0xFF1E1E2C) : Colors.white;

  Color _textPrimary(BuildContext context) =>
      _isDark(context) ? Colors.white : Colors.black87;

  Color _textSecondary(BuildContext context) =>
      _isDark(context) ? Colors.grey.shade400 : Colors.grey.shade700;

  Color _textTertiary(BuildContext context) =>
      _isDark(context) ? Colors.grey.shade500 : Colors.grey.shade500;

  Color _borderColor(BuildContext context) =>
      _isDark(context) ? Colors.white10 : Colors.grey.shade200;

  // -------------------------------------------------------------------------
  // EVENT COLOR
  // -------------------------------------------------------------------------

  Color _eventColor(SafetyEventType type) {
    switch (type) {
      case SafetyEventType.safeMonitoring:
        return _safeGreen;

      case SafetyEventType.riskScoreChange:
        return _warningAmber;

      case SafetyEventType.unexpectedRoute:
      case SafetyEventType.suspiciousTransport:
        return _prepareOrange;

      case SafetyEventType.abnormalMovement:
        return _warningAmber;

      case SafetyEventType.emergencyVoice:
      case SafetyEventType.smartSosEmergency:
      case SafetyEventType.manualSosTriggered:
      case SafetyEventType.emergencyEscapeActivated:
        return _emergencyRed;

      case SafetyEventType.smartSosWarning:
        return _warningAmber;

      case SafetyEventType.smartSosPrepare:
        return _prepareOrange;

      case SafetyEventType.sosCancelled:
        return _purple;

    // ---------------------------------------------------------------------
    // SAFE ZONE EVENTS
    // ---------------------------------------------------------------------

      case SafetyEventType.safeZoneCreated:
        return _purple;

      case SafetyEventType.safeZoneEnter:
        return _safeGreen;

      case SafetyEventType.safeZoneExit:
        return _warningAmber;

      case SafetyEventType.safeZoneEnabled:
        return _safeGreen;

      case SafetyEventType.safeZoneDisabled:
        return _warningAmber;

      case SafetyEventType.locationSharingStarted:
        return _safeGreen;

      case SafetyEventType.locationSharingStopped:
        return _purple;
    }
  }

  // -------------------------------------------------------------------------
  // EVENT ICON
  // -------------------------------------------------------------------------

  IconData _eventIcon(SafetyEventType type) {
    switch (type) {
      case SafetyEventType.safeMonitoring:
        return Icons.shield_rounded;

      case SafetyEventType.riskScoreChange:
        return Icons.trending_up_rounded;

      case SafetyEventType.unexpectedRoute:
        return Icons.wrong_location_rounded;

      case SafetyEventType.abnormalMovement:
        return Icons.vibration_rounded;

      case SafetyEventType.emergencyVoice:
        return Icons.record_voice_over_rounded;

      case SafetyEventType.suspiciousTransport:
        return Icons.directions_car_rounded;

      case SafetyEventType.smartSosWarning:
        return Icons.warning_amber_rounded;

      case SafetyEventType.smartSosPrepare:
        return Icons.crisis_alert_rounded;

      case SafetyEventType.smartSosEmergency:
        return Icons.emergency_rounded;

      case SafetyEventType.manualSosTriggered:
        return Icons.sos_rounded;

      case SafetyEventType.sosCancelled:
        return Icons.cancel_rounded;

      case SafetyEventType.emergencyEscapeActivated:
        return Icons.directions_run_rounded;

    // ---------------------------------------------------------------------
    // SAFE ZONE EVENTS
    // ---------------------------------------------------------------------

      case SafetyEventType.safeZoneCreated:
        return Icons.add_location_alt_rounded;

      case SafetyEventType.safeZoneEnter:
        return Icons.location_on_rounded;

      case SafetyEventType.safeZoneExit:
        return Icons.location_off_rounded;

      case SafetyEventType.safeZoneEnabled:
        return Icons.shield_rounded;

      case SafetyEventType.safeZoneDisabled:
        return Icons.shield_outlined;

      case SafetyEventType.locationSharingStarted:
        return Icons.share_location_rounded;

      case SafetyEventType.locationSharingStopped:
        return Icons.location_off_rounded;
    }
  }

  // -------------------------------------------------------------------------
  // RISK HELPERS
  // -------------------------------------------------------------------------

  String _riskEmoji(String riskLevel) {
    switch (riskLevel.toUpperCase()) {
      case 'EMERGENCY':
        return '🔴';

      case 'WARNING':
        return '🟠';

      case 'ATTENTION':
        return '🟡';

      case 'SAFE':
      default:
        return '🟢';
    }
  }

  Color _riskColor(String riskLevel) {
    switch (riskLevel.toUpperCase()) {
      case 'EMERGENCY':
        return _emergencyRed;

      case 'WARNING':
        return _prepareOrange;

      case 'ATTENTION':
        return _warningAmber;

      case 'SAFE':
      default:
        return _safeGreen;
    }
  }

  // -------------------------------------------------------------------------
  // TIME FORMAT
  // -------------------------------------------------------------------------

  String _formatTime(DateTime dt) {
    final int hour12 =
    dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);

    final String minute = dt.minute.toString().padLeft(2, '0');

    final String period = dt.hour >= 12 ? 'PM' : 'AM';

    return "$hour12:$minute $period";
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();

    final today = DateTime(
      now.year,
      now.month,
      now.day,
    );

    final yesterday = today.subtract(
      const Duration(days: 1),
    );

    final eventDate = DateTime(
      dt.year,
      dt.month,
      dt.day,
    );

    final timeStr = _formatTime(dt);

    if (eventDate == today) {
      return "Today • $timeStr";
    }

    if (eventDate == yesterday) {
      return "Yesterday • $timeStr";
    }

    return "${_monthNames[dt.month - 1]} ${dt.day} • $timeStr";
  }

  // -------------------------------------------------------------------------
  // DELETE SINGLE EVENT
  // -------------------------------------------------------------------------

  void _deleteEvent(SafetyEvent event) {
    SafetyHistoryService.instance.deleteEvent(
      event.eventId,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "\"${event.title}\" removed",
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  // -------------------------------------------------------------------------
  // CLEAR CONFIRMATION
  // -------------------------------------------------------------------------

  void _showClearDialog() {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            "Clear Safety Timeline",
            style: TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            "This will permanently remove all recorded safety events "
                "from your history. This action cannot be undone.",
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
              },
              child: const Text(
                "Cancel",
                style: TextStyle(
                  color: Colors.grey,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _emergencyRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                SafetyHistoryService.instance.clearHistory();

                Navigator.pop(ctx);
              },
              child: const Text("Clear All"),
            ),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // BUILD
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final events = SafetyHistoryService.instance.events;

    final isLoading =
        SafetyHistoryService.instance.isLoading;

    return Scaffold(
      backgroundColor: _bgColor(context),
      appBar: AppBar(
        backgroundColor: _purple,
        foregroundColor: Colors.white,
        title: const Text(
          "Safety Timeline",
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (events.isNotEmpty)
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
              ),
              tooltip: "Clear Timeline",
              onPressed: _showClearDialog,
            ),
          IconButton(
            icon: const Icon(
              Icons.refresh_rounded,
            ),
            tooltip: "Refresh",
            onPressed: _loadEvents,
          ),
        ],
      ),
      body: isLoading && events.isEmpty
          ? const Center(
        child: CircularProgressIndicator(
          color: _purple,
        ),
      )
          : events.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
        color: _purple,
        onRefresh: _loadEvents,
        child: _buildTimeline(events),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // EMPTY STATE
  // -------------------------------------------------------------------------

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 40,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _purple.withValues(
                  alpha: 0.08,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.timeline_rounded,
                size: 56,
                color: _purple.withValues(
                  alpha: 0.5,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "No Safety Events Yet",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: _textPrimary(context),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              "Your safety timeline will appear here as SheShield AI "
                  "monitors your environment and detects risk-level changes.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: _textSecondary(context),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _loadEvents,
              icon: const Icon(
                Icons.refresh_rounded,
              ),
              label: const Text("Refresh"),
              style: OutlinedButton.styleFrom(
                foregroundColor: _purple,
                side: const BorderSide(
                  color: _purple,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TIMELINE LIST
  // -------------------------------------------------------------------------

  Widget _buildTimeline(
      List<SafetyEvent> events,
      ) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 20,
      ),
      itemCount: events.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildSummaryHeader(events);
        }

        final event = events[index - 1];

        final isFirst = index == 1;

        final isLast = index == events.length;

        return _buildTimelineItem(
          event: event,
          isFirst: isFirst,
          isLast: isLast,
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // SUMMARY HEADER
  // -------------------------------------------------------------------------

  Widget _buildSummaryHeader(
      List<SafetyEvent> events,
      ) {
    final emergencyCount = events
        .where(
          (e) =>
      e.eventType ==
          SafetyEventType.smartSosEmergency ||
          e.eventType ==
              SafetyEventType.manualSosTriggered ||
          e.eventType ==
              SafetyEventType.emergencyEscapeActivated,
    )
        .length;

    final warningCount = events
        .where(
          (e) =>
      e.eventType ==
          SafetyEventType.smartSosWarning ||
          e.eventType ==
              SafetyEventType.smartSosPrepare ||
          e.eventType ==
              SafetyEventType.abnormalMovement ||
          e.eventType ==
              SafetyEventType.unexpectedRoute ||
          e.eventType ==
              SafetyEventType.suspiciousTransport ||
          e.eventType ==
              SafetyEventType.emergencyVoice ||
          e.eventType ==
              SafetyEventType.riskScoreChange ||
          e.eventType ==
              SafetyEventType.safeZoneExit ||
          e.eventType ==
              SafetyEventType.safeZoneDisabled,
    )
        .length;

    final safeCount = events
        .where(
          (e) =>
      e.eventType ==
          SafetyEventType.safeMonitoring ||
          e.eventType ==
              SafetyEventType.sosCancelled ||
          e.eventType ==
              SafetyEventType.safeZoneCreated ||
          e.eventType ==
              SafetyEventType.safeZoneEnter ||
          e.eventType ==
              SafetyEventType.safeZoneEnabled,
    )
        .length;

    return Container(
      margin: const EdgeInsets.only(
        bottom: 20,
      ),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isDark(context)
              ? [
            _purple.withValues(alpha: 0.12),
            const Color(0xFF1E1E2C),
          ]
              : [
            _purple.withValues(alpha: 0.06),
            Colors.white,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _purple.withValues(
            alpha: _isDark(context) ? 0.25 : 0.15,
          ),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.analytics_rounded,
                color: _purple,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                "TIMELINE SUMMARY",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.3,
                  color: _purple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildStatChip(
                count: emergencyCount,
                label: "Emergency",
                color: _emergencyRed,
              ),
              const SizedBox(width: 10),
              _buildStatChip(
                count: warningCount,
                label: "Warnings",
                color: _warningAmber,
              ),
              const SizedBox(width: 10),
              _buildStatChip(
                count: safeCount,
                label: "Safe",
                color: _safeGreen,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            "${events.length} total events recorded",
            style: TextStyle(
              fontSize: 12,
              color: _textTertiary(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip({
    required int count,
    required String label,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: color.withValues(
            alpha: _isDark(context) ? 0.15 : 0.08,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: color.withValues(
              alpha: _isDark(context) ? 0.35 : 0.2,
            ),
          ),
        ),
        child: Column(
          children: [
            Text(
              "$count",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color.withValues(
                  alpha: 0.8,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TIMELINE ITEM
  // -------------------------------------------------------------------------

  Widget _buildTimelineItem({
    required SafetyEvent event,
    required bool isFirst,
    required bool isLast,
  }) {
    final Color color =
    _eventColor(event.eventType);

    final IconData icon =
    _eventIcon(event.eventType);

    final String emoji =
    _riskEmoji(event.riskLevel);

    final Color riskColor =
    _riskColor(event.riskLevel);

    final String timeStr =
    _formatTimestamp(event.timestamp);

    final bool isEmergency =
        event.eventType ==
            SafetyEventType.smartSosEmergency ||
            event.eventType ==
                SafetyEventType.manualSosTriggered ||
            event.eventType ==
                SafetyEventType.emergencyEscapeActivated;

    const bool canDelete = true;

    Widget card = IntrinsicHeight(
      child: Row(
        crossAxisAlignment:
        CrossAxisAlignment.stretch,
        children: [
          // -----------------------------------------------------------------
          // TIMELINE RAIL
          // -----------------------------------------------------------------

          SizedBox(
            width: 40,
            child: Column(
              children: [
                if (!isFirst)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      color: _isDark(context)
                          ? Colors.grey.shade700
                          : Colors.grey.shade300,
                    ),
                  )
                else
                  const Expanded(
                    child: SizedBox(),
                  ),

                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(
                          alpha: 0.35,
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    icon,
                    size: 10,
                    color: Colors.white,
                  ),
                ),

                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      color: _isDark(context)
                          ? Colors.grey.shade700
                          : Colors.grey.shade300,
                    ),
                  )
                else
                  const Expanded(
                    child: SizedBox(),
                  ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // -----------------------------------------------------------------
          // EVENT CARD
          // -----------------------------------------------------------------

          Expanded(
            child: Container(
              margin: const EdgeInsets.only(
                bottom: 14,
              ),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _cardColor(context),
                borderRadius:
                BorderRadius.circular(14),
                border: Border.all(
                  color: isEmergency
                      ? _emergencyRed.withValues(
                    alpha: _isDark(context)
                        ? 0.4
                        : 0.3,
                  )
                      : _borderColor(context),
                  width:
                  isEmergency ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isEmergency
                        ? _emergencyRed.withValues(
                      alpha: _isDark(context)
                          ? 0.1
                          : 0.06,
                    )
                        : Colors.black.withValues(
                      alpha: _isDark(context)
                          ? 0.15
                          : 0.03,
                    ),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment:
                CrossAxisAlignment.start,
                children: [
                  // Title
                  Row(
                    children: [
                      Text(
                        emoji,
                        style: const TextStyle(
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          event.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight:
                            FontWeight.bold,
                            color: riskColor,
                          ),
                        ),
                      ),
                      Container(
                        padding:
                        const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration:
                        BoxDecoration(
                          color: riskColor
                              .withValues(
                            alpha:
                            _isDark(context)
                                ? 0.2
                                : 0.1,
                          ),
                          borderRadius:
                          BorderRadius.circular(
                            12,
                          ),
                        ),
                        child: Text(
                          "Risk: ${event.riskScore}",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight:
                            FontWeight.w700,
                            color: riskColor,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // Description
                  Text(
                    event.description,
                    style: TextStyle(
                      fontSize: 13,
                      color:
                      _textSecondary(context),
                      height: 1.4,
                    ),
                  ),

                  // Detected signals
                  if (event.detectedSignals
                      .isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children:
                      event.detectedSignals
                          .map(
                            (signal) {
                          return Container(
                            padding:
                            const EdgeInsets
                                .symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration:
                            BoxDecoration(
                              color: color
                                  .withValues(
                                alpha:
                                _isDark(context)
                                    ? 0.15
                                    : 0.06,
                              ),
                              borderRadius:
                              BorderRadius
                                  .circular(8),
                              border:
                              Border.all(
                                color: color
                                    .withValues(
                                  alpha:
                                  _isDark(
                                    context,
                                  )
                                      ? 0.3
                                      : 0.15,
                                ),
                              ),
                            ),
                            child: Text(
                              signal,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight:
                                FontWeight.w500,
                                color: color
                                    .withValues(
                                  alpha: 0.85,
                                ),
                              ),
                            ),
                          );
                        },
                      ).toList(),
                    ),
                  ],

                  const SizedBox(height: 8),

                  // Timestamp
                  Row(
                    children: [
                      Icon(
                        Icons
                            .access_time_rounded,
                        size: 13,
                        color:
                        _textTertiary(context),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _textTertiary(
                            context,
                          ),
                          fontWeight:
                          FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    // -----------------------------------------------------------------------
    // SWIPE TO DELETE
    // -----------------------------------------------------------------------

    if (canDelete) {
      card = Dismissible(
        key: ValueKey(event.eventId),
        direction:
        DismissDirection.endToStart,
        background: Container(
          alignment:
          Alignment.centerRight,
          padding:
          const EdgeInsets.only(
            right: 24,
          ),
          margin:
          const EdgeInsets.only(
            bottom: 14,
          ),
          decoration: BoxDecoration(
            color: _emergencyRed.withValues(
              alpha: 0.12,
            ),
            borderRadius:
            BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.delete_rounded,
            color: _emergencyRed,
            size: 24,
          ),
        ),
        confirmDismiss:
            (direction) async {
          return true;
        },
        onDismissed: (_) {
          _deleteEvent(event);
        },
        child: card,
      );
    }

    return card;
  }
}
