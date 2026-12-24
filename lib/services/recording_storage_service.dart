import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/recording_model.dart';

/// Central singleton service responsible for managing local, private
/// audio and video emergency recordings for SheShield AI.
///
/// Features:
/// - Private sandbox storage in application documents directory
/// - Video persistence from camera XFile
/// - Audio recording via hardware microphone with visible consent
/// - Persistent JSON registry in SharedPreferences
/// - Deletion of files and metadata with user confirmation
/// - Error handling and testability hooks
class RecordingStorageService extends ChangeNotifier {
  RecordingStorageService._internal();
  static final RecordingStorageService instance = RecordingStorageService._internal();

  static const String _registryKey = 'sheshield_recordings_registry';

  Directory? _customBaseDir;
  AudioRecorder? _audioRecorder;

  List<RecordingModel> _recordings = [];
  bool _isInitialized = false;
  bool _isRecordingAudio = false;
  DateTime? _audioRecordingStartTime;
  String? _activeAudioPath;
  String _activeAudioTriggerReason = "Manual Audio Note";

  List<RecordingModel> get recordings => List.unmodifiable(_recordings);
  bool get isInitialized => _isInitialized;
  bool get isRecordingAudio => _isRecordingAudio;

  /// Visible for testing: inject a custom base directory to avoid platform channels.
  @visibleForTesting
  void setCustomBaseDirectory(Directory? dir) {
    _customBaseDir = dir;
  }

  /// Initialize service directories and load cached recording registry.
  Future<void> initialize() async {
    try {
      final baseDir = await _getBaseDirectory();
      final videosDir = Directory(p.join(baseDir.path, 'videos'));
      final audioDir = Directory(p.join(baseDir.path, 'audio'));

      if (!await videosDir.exists()) await videosDir.create(recursive: true);
      if (!await audioDir.exists()) await audioDir.create(recursive: true);

      await _loadRegistry();
      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint("RecordingStorageService initialize error: $e");
    }
  }

  Future<Directory> _getBaseDirectory() async {
    if (_customBaseDir != null) return _customBaseDir!;
    try {
      final appDocDir = await getApplicationDocumentsDirectory();
      final target = Directory(p.join(appDocDir.path, 'sheshield_recordings'));
      if (!await target.exists()) await target.create(recursive: true);
      return target;
    } catch (_) {
      final temp = Directory.systemTemp.createTempSync('sheshield_rec_');
      return temp;
    }
  }

  Future<void> _loadRegistry() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(_registryKey);
      if (rawJson != null && rawJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(rawJson) as List<dynamic>;
        _recordings = list
            .map((item) => RecordingModel.fromMap(item as Map<String, dynamic>))
            .where((rec) => File(rec.filePath).existsSync())
            .toList();
        _recordings.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      }
    } catch (e) {
      debugPrint("Failed to load recording registry: $e");
      _recordings = [];
    }
  }

  Future<void> _saveRegistry() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = _recordings.map((r) => r.toMap()).toList();
      await prefs.setString(_registryKey, jsonEncode(data));
    } catch (e) {
      debugPrint("Failed to save recording registry: $e");
    }
  }

  // ===========================================================================
  // VIDEO RECORDING STORAGE
  // ===========================================================================

  /// Saves a temporary video file (from CameraController XFile) into the
  /// private application recordings directory and registers it.
  Future<RecordingModel?> saveVideoRecording({
    required dynamic xFile, // Accepts XFile or File or String path
    required int durationSeconds,
    String triggerReason = "Emergency Shield",
    String? customTitle,
  }) async {
    try {
      final baseDir = await _getBaseDirectory();
      final videosDir = Directory(p.join(baseDir.path, 'videos'));
      if (!await videosDir.exists()) await videosDir.create(recursive: true);

      final now = DateTime.now();
      final timestampStr = _formatTimestampForFilename(now);
      var destPath = p.join(videosDir.path, 'REC_VID_$timestampStr.mp4');
      int counter = 1;
      while (await File(destPath).exists()) {
        destPath = p.join(videosDir.path, 'REC_VID_${timestampStr}_$counter.mp4');
        counter++;
      }

      String sourcePath = '';
      if (xFile is String) {
        sourcePath = xFile;
      } else {
        sourcePath = xFile.path as String;
      }

      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) {
        debugPrint("saveVideoRecording: source file does not exist at $sourcePath");
        return null;
      }

      // Copy file into private internal storage
      final destFile = await sourceFile.copy(destPath);
      final fileSize = await destFile.length();

      // Clean up temporary cache file if different
      if (sourceFile.path != destFile.path) {
        try {
          await sourceFile.delete();
        } catch (_) {}
      }

      final title = customTitle ??
          "Emergency Video - ${_formatDateForTitle(now)}";

      final model = RecordingModel(
        id: 'vid_${now.millisecondsSinceEpoch}',
        title: title,
        filePath: destPath,
        type: RecordingType.video,
        createdAt: now,
        durationSeconds: durationSeconds > 0 ? durationSeconds : 1,
        fileSizeBytes: fileSize,
        triggerReason: triggerReason,
      );

      _recordings.insert(0, model);
      await _saveRegistry();
      notifyListeners();
      return model;
    } catch (e) {
      debugPrint("Error saving video recording: $e");
      return null;
    }
  }

  // ===========================================================================
  // AUDIO RECORDING (Hardware Microphone with User Consent)
  // ===========================================================================

  /// Starts recording audio locally to a private file.
  /// Requires explicit user action and displays a visible UI indicator.
  Future<bool> startAudioRecording({
    String triggerReason = "Manual Audio Note",
  }) async {
    try {
      _audioRecorder ??= AudioRecorder();

      final hasPermission = await _audioRecorder!.hasPermission();
      if (!hasPermission) {
        debugPrint("Audio recording permission denied.");
        return false;
      }

      final baseDir = await _getBaseDirectory();
      final audioDir = Directory(p.join(baseDir.path, 'audio'));
      if (!await audioDir.exists()) await audioDir.create(recursive: true);

      final now = DateTime.now();
      final timestampStr = _formatTimestampForFilename(now);
      var targetPath = p.join(audioDir.path, 'REC_AUD_$timestampStr.m4a');
      int counter = 1;
      while (await File(targetPath).exists()) {
        targetPath = p.join(audioDir.path, 'REC_AUD_${timestampStr}_$counter.m4a');
        counter++;
      }

      await _audioRecorder!.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: targetPath,
      );

      _isRecordingAudio = true;
      _audioRecordingStartTime = now;
      _activeAudioPath = targetPath;
      _activeAudioTriggerReason = triggerReason;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("Error starting audio recording: $e");
      _isRecordingAudio = false;
      return false;
    }
  }

  /// Stops the current audio recording, computes duration, and registers the file.
  Future<RecordingModel?> stopAudioRecording({String? customTitle}) async {
    if (!_isRecordingAudio || _audioRecorder == null) return null;

    try {
      final savedPath = await _audioRecorder!.stop();
      final now = DateTime.now();
      final duration = _audioRecordingStartTime != null
          ? now.difference(_audioRecordingStartTime!).inSeconds
          : 0;

      final path = savedPath ?? _activeAudioPath;
      _isRecordingAudio = false;
      _audioRecordingStartTime = null;

      if (path == null) {
        notifyListeners();
        return null;
      }

      final file = File(path);
      if (!await file.exists()) {
        notifyListeners();
        return null;
      }

      final fileSize = await file.length();
      final title = customTitle ??
          "Audio Evidence - ${_formatDateForTitle(now)}";

      final model = RecordingModel(
        id: 'aud_${now.millisecondsSinceEpoch}',
        title: title,
        filePath: path,
        type: RecordingType.audio,
        createdAt: now,
        durationSeconds: duration > 0 ? duration : 1,
        fileSizeBytes: fileSize,
        triggerReason: _activeAudioTriggerReason,
      );

      _recordings.insert(0, model);
      await _saveRegistry();
      notifyListeners();
      return model;
    } catch (e) {
      debugPrint("Error stopping audio recording: $e");
      _isRecordingAudio = false;
      notifyListeners();
      return null;
    }
  }

  /// Cancels and discards active audio recording.
  Future<void> cancelAudioRecording() async {
    if (!_isRecordingAudio || _audioRecorder == null) return;
    try {
      final path = await _audioRecorder!.stop();
      _isRecordingAudio = false;
      _audioRecordingStartTime = null;
      if (path != null) {
        final f = File(path);
        if (await f.exists()) await f.delete();
      }
      notifyListeners();
    } catch (e) {
      debugPrint("Error cancelling audio recording: $e");
      _isRecordingAudio = false;
      notifyListeners();
    }
  }

  /// Saves an existing audio file into private application storage and registers it.
  Future<RecordingModel?> saveAudioRecording({
    required String sourceFilePath,
    required int durationSeconds,
    String triggerReason = "Audio Evidence",
    String? customTitle,
  }) async {
    try {
      final baseDir = await _getBaseDirectory();
      final audioDir = Directory(p.join(baseDir.path, 'audio'));
      if (!await audioDir.exists()) await audioDir.create(recursive: true);

      final sourceFile = File(sourceFilePath);
      if (!await sourceFile.exists()) {
        debugPrint("saveAudioRecording: source file does not exist at $sourceFilePath");
        return null;
      }

      final now = DateTime.now();
      final timestampStr = _formatTimestampForFilename(now);
      var destPath = p.join(audioDir.path, 'REC_AUD_$timestampStr.m4a');
      int counter = 1;
      while (await File(destPath).exists()) {
        destPath = p.join(audioDir.path, 'REC_AUD_${timestampStr}_$counter.m4a');
        counter++;
      }

      final destFile = await sourceFile.copy(destPath);
      final fileSize = await destFile.length();

      if (sourceFile.path != destFile.path) {
        try {
          await sourceFile.delete();
        } catch (_) {}
      }

      final title = customTitle ?? "Audio Evidence - ${_formatDateForTitle(now)}";

      final model = RecordingModel(
        id: 'aud_${now.millisecondsSinceEpoch}',
        title: title,
        filePath: destPath,
        type: RecordingType.audio,
        createdAt: now,
        durationSeconds: durationSeconds > 0 ? durationSeconds : 1,
        fileSizeBytes: fileSize,
        triggerReason: triggerReason,
      );

      _recordings.insert(0, model);
      await _saveRegistry();
      notifyListeners();
      return model;
    } catch (e) {
      debugPrint("Error saving audio recording: $e");
      return null;
    }
  }

  // ===========================================================================
  // DELETE & MANAGEMENT
  // ===========================================================================

  /// Deletes a recording file from local storage and removes it from the registry.
  Future<bool> deleteRecording(String id) async {
    try {
      final index = _recordings.indexWhere((r) => r.id == id);
      if (index == -1) return false;

      final recording = _recordings[index];
      final file = File(recording.filePath);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (e) {
          debugPrint("Failed to delete physical file: $e");
        }
      }

      _recordings.removeAt(index);
      await _saveRegistry();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("Error deleting recording: $e");
      return false;
    }
  }

  /// Permanently deletes all recordings from local storage.
  Future<void> clearAllRecordings() async {
    try {
      for (final rec in _recordings) {
        final file = File(rec.filePath);
        if (await file.exists()) {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
      _recordings.clear();
      await _saveRegistry();
      notifyListeners();
    } catch (e) {
      debugPrint("Error clearing recordings: $e");
    }
  }

  // ===========================================================================
  // HELPERS
  // ===========================================================================

  static String _formatTimestampForFilename(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return "$y$m${d}_$h$min$s";
  }

  static String _formatDateForTitle(DateTime dt) {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ];
    final m = months[dt.month - 1];
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final min = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? "PM" : "AM";
    return "$m $d, $h:$min $period";
  }

  @override
  void dispose() {
    _audioRecorder?.dispose();
    super.dispose();
  }
}
