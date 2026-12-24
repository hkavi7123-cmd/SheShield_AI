import 'dart:async';
import 'package:flutter/material.dart';

import '../emergency_shield_screen.dart';
import '../models/recording_model.dart';
import '../services/recording_storage_service.dart';
import '../widgets/audio_player_sheet.dart';
import 'video_player_screen.dart';

/// Comprehensive Recording History Screen for SheShield AI.
///
/// Features:
/// - Categorized list of all locally saved emergency audio and video recordings
/// - Filter tabs: All, Videos, Audio
/// - Replay videos via VideoPlayerScreen
/// - Replay audio via AudioPlayerSheet
/// - Delete individual recordings or Clear All with confirmation dialogs
/// - Explicit user-consented audio evidence recorder with visible recording indicators
/// - Quick launcher for Emergency Shield Video
/// - Private local storage presentation with date, time, duration, and file size
class RecordingHistoryScreen extends StatefulWidget {
  const RecordingHistoryScreen({super.key});

  @override
  State<RecordingHistoryScreen> createState() => _RecordingHistoryScreenState();
}

class _RecordingHistoryScreenState extends State<RecordingHistoryScreen>
    with SingleTickerProviderStateMixin {
  final RecordingStorageService _storage = RecordingStorageService.instance;

  int _selectedFilterIndex = 0; // 0: All, 1: Videos, 2: Audio

  static const Color primaryPurple = Color(0xFF6C3EF4);
  static const Color accentRed = Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _storage.addListener(_onServiceUpdate);
  }

  @override
  void dispose() {
    _storage.removeListener(_onServiceUpdate);
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  List<RecordingModel> _getFilteredRecordings() {
    final all = _storage.recordings;
    if (_selectedFilterIndex == 1) {
      return all.where((r) => r.type == RecordingType.video).toList();
    } else if (_selectedFilterIndex == 2) {
      return all.where((r) => r.type == RecordingType.audio).toList();
    }
    return all;
  }

  // ===========================================================================
  // DELETE DIALOGS
  // ===========================================================================

  void _confirmDeleteRecording(RecordingModel recording) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E1A2C) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: accentRed),
            SizedBox(width: 8),
            Text("Delete Recording", style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          "Are you sure you want to permanently delete \"${recording.title}\"? This action cannot be undone.",
        ),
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
              await _storage.deleteRecording(recording.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("Recording deleted successfully."),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }

  void _confirmClearAll() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E1A2C) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: accentRed),
            SizedBox(width: 8),
            Text("Clear All Recordings", style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          "This will permanently delete all saved audio and video recordings stored locally on this device.",
        ),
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
              await _storage.clearAllRecordings();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("All recordings cleared."),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text("Clear All"),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // AUDIO EVIDENCE RECORDER MODAL (Explicit User Consent & Visible Indicator)
  // ===========================================================================

  void _openAudioRecorderModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => const _AudioRecorderModalSheet(),
    );
  }

  // ===========================================================================
  // REPLAY HANDLERS
  // ===========================================================================

  void _replayRecording(RecordingModel recording) {
    if (recording.type == RecordingType.video) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => VideoPlayerScreen(recording: recording),
        ),
      );
    } else {
      AudioPlayerSheet.show(
        context,
        recording: recording,
        onDeleted: () => setState(() {}),
      );
    }
  }

  // ===========================================================================
  // BUILD
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F0E17) : const Color(0xFFF7F6FC);
    final cardBg = isDark ? const Color(0xFF1B192A) : Colors.white;
    final borderColor = isDark ? const Color(0xFF2B263E) : const Color(0xFFE9E5F5);
    final textPrimary = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1E1B2E);
    final textSecondary = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    final recordings = _getFilteredRecordings();
    final totalCount = _storage.recordings.length;
    final videoCount = _storage.recordings.where((r) => r.type == RecordingType.video).length;
    final audioCount = _storage.recordings.where((r) => r.type == RecordingType.audio).length;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Recording History",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          if (totalCount > 0)
            IconButton(
              icon: const Icon(Icons.delete_sweep_rounded, color: accentRed),
              tooltip: "Clear All Recordings",
              onPressed: _confirmClearAll,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top Privacy & Consent Banner
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: primaryPurple.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: primaryPurple.withValues(alpha: 0.18)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_rounded, size: 18, color: primaryPurple),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Recordings are stored privately on your device. Accessible only to you.",
                      style: TextStyle(
                        fontSize: 12,
                        color: textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Quick Record Actions Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryPurple,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _openAudioRecorderModal,
                      icon: const Icon(Icons.mic_rounded, size: 18),
                      label: const Text(
                        "+ Audio Note",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryPurple,
                        side: const BorderSide(color: primaryPurple, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const EmergencyShieldScreen(triggeredByShake: false),
                          ),
                        );
                      },
                      icon: const Icon(Icons.videocam_rounded, size: 18),
                      label: const Text(
                        "+ Video Shield",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Filter Tabs Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  _buildFilterChip(0, "All ($totalCount)", isDark),
                  const SizedBox(width: 8),
                  _buildFilterChip(1, "Videos ($videoCount)", isDark),
                  const SizedBox(width: 8),
                  _buildFilterChip(2, "Audio ($audioCount)", isDark),
                ],
              ),
            ),

            const SizedBox(height: 6),

            // Main List View or Empty State
            Expanded(
              child: recordings.isEmpty
                  ? _buildEmptyState(isDark, textPrimary, textSecondary, cardBg, borderColor)
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      itemCount: recordings.length,
                      itemBuilder: (context, index) {
                        final rec = recordings[index];
                        return _buildRecordingCard(
                          recording: rec,
                          isDark: isDark,
                          cardBg: cardBg,
                          borderColor: borderColor,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(int index, String label, bool isDark) {
    final isSelected = _selectedFilterIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilterIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? primaryPurple
                : (isDark ? const Color(0xFF1E1A2C) : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? primaryPurple
                  : (isDark ? const Color(0xFF2B263E) : const Color(0xFFEDE9FE)),
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecordingCard({
    required RecordingModel recording,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final isVideo = recording.type == RecordingType.video;
    final typeColor = isVideo ? const Color(0xFF8B5CF6) : const Color(0xFFF59E0B);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _replayRecording(recording),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Media Type Badge Thumbnail
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: typeColor.withValues(alpha: 0.3)),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        isVideo ? Icons.videocam_rounded : Icons.mic_rounded,
                        color: typeColor,
                        size: 26,
                      ),
                      Positioned(
                        bottom: 3,
                        child: Text(
                          isVideo ? "VIDEO" : "AUDIO",
                          style: TextStyle(
                            fontSize: 7.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: typeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 14),

                // Content Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recording.title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.access_time_rounded, size: 12, color: textSecondary),
                          const SizedBox(width: 4),
                          Text(
                            "${recording.formattedDuration}  •  ${recording.formattedSize}",
                            style: TextStyle(fontSize: 11.5, color: textSecondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: primaryPurple.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              recording.triggerReason,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: primaryPurple,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            recording.formattedDate.split('•').first.trim(),
                            style: TextStyle(fontSize: 10.5, color: textSecondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Action Buttons
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: primaryPurple.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: primaryPurple,
                          size: 20,
                        ),
                      ),
                      tooltip: "Play Recording",
                      onPressed: () => _replayRecording(recording),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: accentRed, size: 20),
                      tooltip: "Delete",
                      onPressed: () => _confirmDeleteRecording(recording),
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

  Widget _buildEmptyState(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color cardBg,
    Color borderColor,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: primaryPurple.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.folder_special_rounded,
                size: 48,
                color: primaryPurple,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              "No Safety Recordings Found",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Emergency videos captured via Emergency Shield and audio evidence notes will be safely stored here.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              onPressed: _openAudioRecorderModal,
              icon: const Icon(Icons.mic_rounded),
              label: const Text("Record Audio Note Now"),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// AUDIO RECORDER MODAL SHEET (Visible indicators & Clear User Consent)
// =============================================================================

class _AudioRecorderModalSheet extends StatefulWidget {
  const _AudioRecorderModalSheet();

  @override
  State<_AudioRecorderModalSheet> createState() => _AudioRecorderModalSheetState();
}

class _AudioRecorderModalSheetState extends State<_AudioRecorderModalSheet>
    with SingleTickerProviderStateMixin {
  final RecordingStorageService _storage = RecordingStorageService.instance;

  int _recordingSeconds = 0;
  Timer? _timer;
  bool _isSaving = false;
  String _statusMessage = "Ready to record";

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  static const Color accentRed = Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.94, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _startRecordingWithConsent();
  }

  Future<void> _startRecordingWithConsent() async {
    final success = await _storage.startAudioRecording(
      triggerReason: "Manual Audio Note",
    );
    if (!mounted) return;

    if (!success) {
      setState(() {
        _statusMessage = "Microphone access denied or error starting recording.";
      });
      return;
    }

    _recordingSeconds = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() => _recordingSeconds++);
      }
    });

    setState(() {
      _statusMessage = "Recording Audio Evidence...";
    });
  }

  Future<void> _stopAndSave() async {
    _timer?.cancel();
    setState(() => _isSaving = true);

    final recording = await _storage.stopAudioRecording();
    if (!mounted) return;

    Navigator.pop(context);
    if (recording != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Saved: ${recording.title} (${recording.formattedDuration})"),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _cancelAndDiscard() async {
    _timer?.cancel();
    await _storage.cancelAudioRecording();
    if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  String _formatTimer(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return "$mins:$secs";
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1B192A) : Colors.white;
    final textPrimary = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1E1B2E);
    final textSecondary = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Prominent Visible Recording Indicator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: accentRed.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: accentRed.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentRed,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "RECORDING IN PROGRESS • ${_formatTimer(_recordingSeconds)}",
                    style: const TextStyle(
                      color: accentRed,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Pulsing Mic Circle
            ScaleTransition(
              scale: _pulseAnimation,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentRed.withValues(alpha: 0.12),
                  boxShadow: [
                    BoxShadow(
                      color: accentRed.withValues(alpha: 0.25),
                      blurRadius: 24,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.mic_rounded,
                    color: accentRed,
                    size: 52,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Status & Title
            Text(
              "Audio Evidence Recording",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _statusMessage,
              style: TextStyle(fontSize: 13, color: textSecondary),
            ),

            const SizedBox(height: 14),

            // User Consent Notice
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF221F35) : const Color(0xFFF9F8FD),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                "Clear User Consent: Recording is active with visible notification. Audio is stored privately on this device and can be replayed or deleted at any time.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  color: textSecondary,
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Action Buttons (Save & Stop / Discard)
            Row(
              children: [
                Expanded(
                  flex: 1,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textSecondary,
                      side: BorderSide(color: textSecondary.withValues(alpha: 0.3)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _cancelAndDiscard,
                    child: const Text("Discard"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _isSaving ? null : _stopAndSave,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_rounded),
                    label: Text(
                      _isSaving ? "Saving..." : "Save Recording",
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
