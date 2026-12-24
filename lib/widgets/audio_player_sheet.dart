import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';

import '../models/recording_model.dart';
import '../services/recording_storage_service.dart';

/// Interactive modal sheet to play back locally saved SheShield AI emergency audio recordings.
///
/// Features:
/// - Replays local audio files via `AudioPlayer` and `DeviceFileSource`
/// - Play, Pause, Replay, and Seeking slider
/// - Real-time animated audio wave pulses
/// - Error handling for missing or unreadable files
/// - Delete option with confirmation
class AudioPlayerSheet extends StatefulWidget {
  final RecordingModel recording;
  final VoidCallback? onDeleted;

  const AudioPlayerSheet({
    super.key,
    required this.recording,
    this.onDeleted,
  });

  static Future<void> show(
    BuildContext context, {
    required RecordingModel recording,
    VoidCallback? onDeleted,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AudioPlayerSheet(
        recording: recording,
        onDeleted: onDeleted,
      ),
    );
  }

  @override
  State<AudioPlayerSheet> createState() => _AudioPlayerSheetState();
}

class _AudioPlayerSheetState extends State<AudioPlayerSheet> {
  AudioPlayer? _audioPlayer;
  PlayerState _playerState = PlayerState.stopped;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  StreamSubscription? _stateSub;
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _completeSub;

  bool _hasError = false;
  String _errorMessage = '';

  static const Color primaryPurple = Color(0xFF6C3EF4);
  static const Color primaryPurpleDark = Color(0xFF4F27C8);
  static const Color accentRed = Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _initAudioPlayer();
  }

  Future<void> _initAudioPlayer() async {
    final file = File(widget.recording.filePath);
    if (!await file.exists()) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMessage = "Audio file does not exist on local storage.";
        });
      }
      return;
    }

    try {
      final player = AudioPlayer();
      _audioPlayer = player;

      _stateSub = player.onPlayerStateChanged.listen((state) {
        if (mounted) setState(() => _playerState = state);
      });

      _posSub = player.onPositionChanged.listen((pos) {
        if (mounted) setState(() => _position = pos);
      });

      _durSub = player.onDurationChanged.listen((dur) {
        if (mounted) setState(() => _duration = dur);
      });

      _completeSub = player.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _playerState = PlayerState.completed;
            _position = Duration.zero;
          });
        }
      });

      await player.play(DeviceFileSource(file.path));
    } catch (e) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMessage = "Failed to start audio playback: $e";
        });
      }
    }
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _completeSub?.cancel();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: accentRed),
            SizedBox(width: 8),
            Text("Delete Audio", style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          "Are you sure you want to permanently delete this audio recording? This action cannot be undone.",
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
              Navigator.pop(ctx); // Close dialog
              await _audioPlayer?.stop();
              await RecordingStorageService.instance.deleteRecording(widget.recording.id);
              if (mounted) {
                Navigator.pop(context); // Close bottom sheet
                widget.onDeleted?.call();
              }
            },
            child: const Text("Delete Permanently"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1B192A) : Colors.white;
    final textPrimary = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1E1B2E);
    final textSecondary = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final borderColor = isDark ? const Color(0xFF2B263E) : const Color(0xFFEDE9FE);

    final isPlaying = _playerState == PlayerState.playing;
    final isCompleted = _playerState == PlayerState.completed;

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, -4)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),

            const SizedBox(height: 18),

            // Header Row (Icon + Title + Delete)
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: primaryPurple.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    color: primaryPurple,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.recording.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "${widget.recording.formattedDate} • ${widget.recording.formattedSize}",
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: accentRed),
                  tooltip: "Delete Audio",
                  onPressed: _confirmDelete,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Trigger Reason Badge
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: primaryPurple.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: primaryPurple.withValues(alpha: 0.2)),
                ),
                child: Text(
                  "Reason: ${widget.recording.triggerReason}",
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: primaryPurple,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            if (_hasError)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accentRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accentRed.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: accentRed, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage,
                        style: const TextStyle(color: accentRed, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              // Audio Waveform Simulation Visualizer
              Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF221F35) : const Color(0xFFF9F8FD),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(24, (index) {
                    final heightFactor = isPlaying
                        ? ((index % 5 + 2) * 6.0 + ((index * 7) % 12))
                        : ((index % 3 + 1) * 4.0);
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 3.5,
                      height: heightFactor.clamp(6.0, 38.0),
                      decoration: BoxDecoration(
                        color: isPlaying ? primaryPurple : textSecondary.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
              ),

              const SizedBox(height: 14),

              // Slider
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  trackHeight: 3.5,
                  activeTrackColor: primaryPurple,
                  inactiveTrackColor: isDark ? Colors.white12 : Colors.grey.shade200,
                  thumbColor: primaryPurple,
                ),
                child: Slider(
                  value: _position.inMilliseconds.clamp(0, _duration.inMilliseconds).toDouble(),
                  max: _duration.inMilliseconds.toDouble() > 0
                      ? _duration.inMilliseconds.toDouble()
                      : 1.0,
                  onChanged: (val) {
                    _audioPlayer?.seek(Duration(milliseconds: val.toInt()));
                  },
                ),
              ),

              // Timestamps
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatDuration(_position),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      _formatDuration(_duration),
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Player Controls (Rewind 5s, Play/Pause, Forward 5s)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: Icon(Icons.replay_5_rounded, color: textPrimary, size: 28),
                    onPressed: () {
                      final target = _position - const Duration(seconds: 5);
                      _audioPlayer?.seek(target < Duration.zero ? Duration.zero : target);
                    },
                  ),
                  const SizedBox(width: 16),
                  GestureDetector(
                    onTap: () {
                      if (isCompleted) {
                        _audioPlayer?.seek(Duration.zero);
                        _audioPlayer?.resume();
                      } else if (isPlaying) {
                        _audioPlayer?.pause();
                      } else {
                        _audioPlayer?.resume();
                      }
                    },
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [primaryPurple, primaryPurpleDark],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: primaryPurple.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        isCompleted
                            ? Icons.replay_rounded
                            : (isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  IconButton(
                    icon: Icon(Icons.forward_5_rounded, color: textPrimary, size: 28),
                    onPressed: () {
                      final target = _position + const Duration(seconds: 5);
                      if (target < _duration) {
                        _audioPlayer?.seek(target);
                      }
                    },
                  ),
                ],
              ),
            ],

            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
