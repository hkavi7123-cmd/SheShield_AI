import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheshieldai/models/recording_model.dart';
import 'package:sheshieldai/services/recording_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RecordingModel Tests', () {
    test('Serializes and deserializes correctly', () {
      final now = DateTime(2026, 10, 14, 9, 45);
      final model = RecordingModel(
        id: 'rec_123',
        title: 'Emergency Audio Note',
        filePath: '/data/user/0/com.sheshieldai/app_flutter/audio/rec_123.m4a',
        type: RecordingType.audio,
        createdAt: now,
        durationSeconds: 84, // 1 min 24 sec
        fileSizeBytes: 1024 * 1024 * 3 + 500 * 1024, // ~3.5 MB
        triggerReason: 'Manual Audio Note',
      );

      final jsonString = model.toJson();
      final fromJson = RecordingModel.fromJson(jsonString);

      expect(fromJson.id, 'rec_123');
      expect(fromJson.title, 'Emergency Audio Note');
      expect(fromJson.type, RecordingType.audio);
      expect(fromJson.durationSeconds, 84);
      expect(fromJson.formattedDuration, '01:24');
      expect(fromJson.formattedSize, '3.5 MB');
      expect(fromJson.triggerReason, 'Manual Audio Note');
      expect(fromJson.formattedDate, contains('Oct 14, 2026'));
    });

    test('Formatted size handles bytes, KB, and MB accurately', () {
      final bModel = RecordingModel(
        id: '1',
        title: 'B',
        filePath: '',
        type: RecordingType.audio,
        createdAt: DateTime(2026, 1, 1),
        durationSeconds: 5,
        fileSizeBytes: 800,
        triggerReason: '',
      );
      expect(bModel.formattedSize, '800 B');

      final kbModel = RecordingModel(
        id: '2',
        title: 'KB',
        filePath: '',
        type: RecordingType.audio,
        createdAt: DateTime(2026, 1, 1),
        durationSeconds: 5,
        fileSizeBytes: 512 * 1024,
        triggerReason: '',
      );
      expect(kbModel.formattedSize, '512.0 KB');

      final mbModel = RecordingModel(
        id: '3',
        title: 'MB',
        filePath: '',
        type: RecordingType.video,
        createdAt: DateTime(2026, 1, 1),
        durationSeconds: 30,
        fileSizeBytes: 12 * 1024 * 1024,
        triggerReason: '',
      );
      expect(mbModel.formattedSize, '12.0 MB');
    });
  });

  group('RecordingStorageService Local Storage & Persistence Tests', () {
    late Directory tempDir;
    late RecordingStorageService service;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tempDir = Directory.systemTemp.createTempSync('sheshield_test_rec_');
      service = RecordingStorageService.instance;
      service.setCustomBaseDirectory(tempDir);
      await service.initialize();
      await service.clearAllRecordings();
    });

    tearDown(() {
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    test('Initializes recording directories on local storage', () {
      expect(Directory('${tempDir.path}/videos').existsSync(), isTrue);
      expect(Directory('${tempDir.path}/audio').existsSync(), isTrue);
      expect(service.isInitialized, isTrue);
      expect(service.recordings, isEmpty);
    });

    test('Saves video recording from temporary file to private storage', () async {
      // Create simulated camera recorded video file
      final tempSource = File('${tempDir.path}/temp_camera_output.mp4');
      tempSource.writeAsStringSync('dummy video binary data for testing');

      final saved = await service.saveVideoRecording(
        xFile: tempSource.path,
        durationSeconds: 15,
        triggerReason: 'Emergency Shield (Shake)',
      );

      expect(saved, isNotNull);
      expect(saved!.type, RecordingType.video);
      expect(saved.durationSeconds, 15);
      expect(saved.triggerReason, 'Emergency Shield (Shake)');
      expect(service.recordings.length, 1);

      // Verify the file was stored in private videos directory
      final storedFile = File(saved.filePath);
      expect(storedFile.existsSync(), isTrue);
      expect(storedFile.path, contains('videos'));
      expect(storedFile.lengthSync(), greaterThan(0));
    });

    test('Persists and loads recording registry across service re-initialization', () async {
      final tempSource = File('${tempDir.path}/temp_test_video.mp4');
      tempSource.writeAsStringSync('sample content');

      await service.saveVideoRecording(
        xFile: tempSource.path,
        durationSeconds: 8,
        triggerReason: 'Emergency Shield',
      );
      expect(service.recordings.length, 1);

      // Re-initialize to simulate app restart
      await service.initialize();
      expect(service.recordings.length, 1);
      expect(service.recordings.first.durationSeconds, 8);
    });

    test('Deletes recording removes physical file and registry entry', () async {
      final tempSource = File('${tempDir.path}/temp_delete_test.mp4');
      tempSource.writeAsStringSync('to be deleted');

      final saved = await service.saveVideoRecording(
        xFile: tempSource.path,
        durationSeconds: 10,
        triggerReason: 'Manual Video',
      );
      expect(service.recordings.length, 1);
      final storedPath = saved!.filePath;
      expect(File(storedPath).existsSync(), isTrue);

      final deleted = await service.deleteRecording(saved.id);
      expect(deleted, isTrue);
      expect(service.recordings, isEmpty);
      expect(File(storedPath).existsSync(), isFalse);
    });

    test('Clear all recordings deletes all files from local storage', () async {
      final temp1 = File('${tempDir.path}/t1.mp4');
      temp1.writeAsStringSync('vid1');
      final temp2 = File('${tempDir.path}/t2.mp4');
      temp2.writeAsStringSync('vid2');

      final r1 = await service.saveVideoRecording(xFile: temp1.path, durationSeconds: 5);
      final r2 = await service.saveVideoRecording(xFile: temp2.path, durationSeconds: 6);

      expect(service.recordings.length, 2);
      expect(File(r1!.filePath).existsSync(), isTrue);
      expect(File(r2!.filePath).existsSync(), isTrue);

      await service.clearAllRecordings();
      expect(service.recordings, isEmpty);
      expect(File(r1.filePath).existsSync(), isFalse);
      expect(File(r2.filePath).existsSync(), isFalse);
    });

    test('Saves audio recording to private storage and registers metadata', () async {
      final tempAudio = File('${tempDir.path}/temp_sample_audio.m4a');
      tempAudio.writeAsStringSync('sample audio bytes');

      final saved = await service.saveAudioRecording(
        sourceFilePath: tempAudio.path,
        durationSeconds: 42,
        triggerReason: 'Custom Audio Note',
      );

      expect(saved, isNotNull);
      expect(saved!.type, RecordingType.audio);
      expect(saved.durationSeconds, 42);
      expect(saved.triggerReason, 'Custom Audio Note');
      expect(service.recordings.length, 1);

      final storedFile = File(saved.filePath);
      expect(storedFile.existsSync(), isTrue);
      expect(storedFile.path, contains('audio'));
    });

    test('Never overwrites existing recordings with same timestamp (collision prevention)', () async {
      final temp1 = File('${tempDir.path}/video_src_1.mp4');
      temp1.writeAsStringSync('video content 1');
      final temp2 = File('${tempDir.path}/video_src_2.mp4');
      temp2.writeAsStringSync('video content 2');

      final r1 = await service.saveVideoRecording(xFile: temp1.path, durationSeconds: 5);
      final r2 = await service.saveVideoRecording(xFile: temp2.path, durationSeconds: 10);

      expect(r1, isNotNull);
      expect(r2, isNotNull);
      expect(r1!.filePath, isNot(equals(r2!.filePath)));
      expect(File(r1.filePath).existsSync(), isTrue);
      expect(File(r2.filePath).existsSync(), isTrue);
      expect(File(r1.filePath).readAsStringSync(), 'video content 1');
      expect(File(r2.filePath).readAsStringSync(), 'video content 2');
    });
  });
}
