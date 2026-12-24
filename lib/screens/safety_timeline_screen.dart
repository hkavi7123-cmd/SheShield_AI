import 'package:flutter/material.dart';

import '../smart_sos_service.dart';
import '../services/safety_timeline_service.dart';

/// Premium Safety Timeline screen showing the chronological history
/// of AI risk-level changes detected by SheShield AI.
class SafetyTimelineScreen extends StatefulWidget {
  const SafetyTimelineScreen({super.key});

  @override
  State<SafetyTimelineScreen> createState() => _SafetyTimelineScreenState();
}

class _SafetyTimelineScreenState extends State<SafetyTimelineScreen> {
  // -------------------------------------------------------------------------
  // DESIGN CONSTANTS (SheShield AI palette)
  // -------------------------------------------------------------------------

  static const Color _purple = Color(0xFF6C3EF4);
  static const Color _emergencyRed = Color(0xFFFF3B30);
  static const Color _safeGreen = Color(0xFF34C759);
  static const Color _warningAmber = Color(0xFFFF9500);
  static const Color _prepareOrange = Color(0xFFFF6B00);
  static const Color _bgColor = Color(0xFFF5F3FF);

  static const List<String> _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  // -------------------------------------------------------------------------
  // LIFECYCLE
  // -------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    SafetyTimelineService.instance.addListener(_onTimelineChanged);
  }

  @override
  void dispose() {
    SafetyTimelineService.instance.removeListener(_onTimelineChanged);
    super.dispose();
  }

  void _onTimelineChanged() {
    if (mounted) setState(() {});
  }

  // -------------------------------------------------------------------------
  // HELPERS
  // -------------------------------------------------------------------------

  Color _levelColor(SmartSosLevel level) {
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

  IconData _levelIcon(SmartSosLevel level) {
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

  String _levelLabel(SmartSosLevel level) {
    switch (level) {
      case SmartSosLevel.monitoring:
        return "Safe";
      case SmartSosLevel.warning:
        return "Warning";
      case SmartSosLevel.prepare:
        return "Prepare";
      case SmartSosLevel.emergency:
        return "Emergency";
    }
  }

  String _levelEmoji(SmartSosLevel level) {
    switch (level) {
      case SmartSosLevel.monitoring:
        return "🟢";
      case SmartSosLevel.warning:
        return "🟡";
      case SmartSosLevel.prepare:
        return "🟠";
      case SmartSosLevel.emergency:
        return "🔴";
    }
  }

  String _formatTime(DateTime dt) {
    final int hour12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final String minute = dt.minute.toString().padLeft(2, '0');
    final String period = dt.hour >= 12 ? 'PM' : 'AM';
    return "$hour12:$minute $period";
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final eventDate = DateTime(dt.year, dt.month, dt.day);

    final timeStr = _formatTime(dt);

    if (eventDate == today) {
      return "Today • $timeStr";
    } else if (eventDate == yesterday) {
      return "Yesterday • $timeStr";
    } else {
      return "${_monthNames[dt.month - 1]} ${dt.day} • $timeStr";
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
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text(
            "This will remove all recorded safety events. This action cannot be undone.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                "Cancel",
                style: TextStyle(color: Colors.grey),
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
                SafetyTimelineService.instance.clearTimeline();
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
    final events = SafetyTimelineService.instance.events;

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _purple,
        foregroundColor: Colors.white,
        title: const Text(
          "Safety Timeline",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (events.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: "Clear Timeline",
              onPressed: _showClearDialog,
            ),
        ],
      ),
      body: events.isEmpty ? _buildEmptyState() : _buildTimeline(events),
    );
  }

  // -------------------------------------------------------------------------
  // EMPTY STATE
  // -------------------------------------------------------------------------

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _purple.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.timeline_rounded,
                size: 56,
                color: _purple.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              "No Safety Events Yet",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              "Your safety timeline will appear here as SheShield AI monitors your environment and detects risk-level changes.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
                height: 1.5,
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

  Widget _buildTimeline(List<SafetyTimelineEvent> events) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      itemCount: events.length + 1, // +1 for the header summary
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

  Widget _buildSummaryHeader(List<SafetyTimelineEvent> events) {
    final emergencyCount =
        events.where((e) => e.smartSosLevel == SmartSosLevel.emergency).length;
    final warningCount =
        events.where((e) => e.smartSosLevel == SmartSosLevel.warning ||
            e.smartSosLevel == SmartSosLevel.prepare).length;
    final safeCount =
        events.where((e) => e.smartSosLevel == SmartSosLevel.monitoring).length;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _purple.withValues(alpha: 0.06),
            Colors.white,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _purple.withValues(alpha: 0.15),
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
              color: Colors.grey.shade600,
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: color.withValues(alpha: 0.2),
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
                color: color.withValues(alpha: 0.8),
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
    required SafetyTimelineEvent event,
    required bool isFirst,
    required bool isLast,
  }) {
    final Color color = _levelColor(event.smartSosLevel);
    final IconData icon = _levelIcon(event.smartSosLevel);
    final String label = _levelLabel(event.smartSosLevel);
    final String emoji = _levelEmoji(event.smartSosLevel);
    final String timeStr = _formatTimestamp(event.timestamp);
    final bool isEmergency =
        event.smartSosLevel == SmartSosLevel.emergency;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---------------------------------------------------------------
          // TIMELINE RAIL (vertical line + dot)
          // ---------------------------------------------------------------
          SizedBox(
            width: 40,
            child: Column(
              children: [
                // Top connector line
                if (!isFirst)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      color: Colors.grey.shade300,
                    ),
                  )
                else
                  const Expanded(child: SizedBox()),

                // Center dot
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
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

                // Bottom connector line
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      color: Colors.grey.shade300,
                    ),
                  )
                else
                  const Expanded(child: SizedBox()),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // ---------------------------------------------------------------
          // EVENT CARD
          // ---------------------------------------------------------------
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isEmergency
                      ? _emergencyRed.withValues(alpha: 0.3)
                      : Colors.grey.shade200,
                  width: isEmergency ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isEmergency
                        ? _emergencyRed.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Level header
                  Row(
                    children: [
                      Text(
                        emoji,
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      const Spacer(),
                      // Risk score badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "Risk: ${event.riskScore}",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // Message
                  Text(
                    event.message,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade700,
                      height: 1.4,
                    ),
                  ),

                  // Detected signals
                  if (event.detectedSignals.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: event.detectedSignals.map((signal) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: color.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Text(
                            signal,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: color.withValues(alpha: 0.85),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],

                  const SizedBox(height: 8),

                  // Timestamp
                  Text(
                    timeStr,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
