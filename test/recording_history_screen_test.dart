import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheshieldai/models/recording_model.dart';
import 'package:sheshieldai/screens/recording_history_screen.dart';
import 'package:sheshieldai/screens/video_player_screen.dart';
import 'package:sheshieldai/widgets/audio_player_sheet.dart';
import 'package:sheshieldai/services/recording_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RecordingHistoryScreen Widget Tests', () {
    late Directory tempDir;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tempDir = Directory.systemTemp.createTempSync('sheshield_ui_test_');
      final service = RecordingStorageService.instance;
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

    testWidgets('Renders empty state cleanly when no recordings exist',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RecordingHistoryScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Recording History'), findsOneWidget);
      expect(find.text('No Safety Recordings Found'), findsOneWidget);
      expect(find.text('+ Audio Note'), findsOneWidget);
      expect(find.text('+ Video Shield'), findsOneWidget);
      expect(find.text('Record Audio Note Now'), findsOneWidget);
      expect(find.textContaining('All (0)'), findsOneWidget);
      expect(find.textContaining('Videos (0)'), findsOneWidget);
      expect(find.textContaining('Audio (0)'), findsOneWidget);
    });

    testWidgets('Renders saved video and audio recordings with metadata and filters',
        (WidgetTester tester) async {
      final service = RecordingStorageService.instance;

      await tester.runAsync(() async {
        final vFile = File('${tempDir.path}/test_video.mp4');
        vFile.writeAsStringSync('dummy_vid');
        await service.saveVideoRecording(
          xFile: vFile.path,
          durationSeconds: 42,
          triggerReason: 'Emergency Shield (Shake)',
          customTitle: 'Distress Video 1',
        );

        final aFile = File('${tempDir.path}/audio/test_audio.m4a');
        aFile.parent.createSync(recursive: true);
        aFile.writeAsStringSync('dummy_aud');

        final audioRec = RecordingModel(
          id: 'aud_test',
          title: 'Voice Note 1',
          filePath: aFile.path,
          type: RecordingType.audio,
          createdAt: DateTime.now(),
          durationSeconds: 15,
          fileSizeBytes: 2048,
          triggerReason: 'Manual Audio Note',
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'sheshield_recordings_registry',
          '[${service.recordings.first.toJson()}, ${audioRec.toJson()}]',
        );
        await service.initialize();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: RecordingHistoryScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Distress Video 1'), findsOneWidget);
      expect(find.text('Voice Note 1'), findsOneWidget);
      expect(find.text('VIDEO'), findsOneWidget);
      expect(find.text('AUDIO'), findsOneWidget);
      expect(find.textContaining('All (2)'), findsOneWidget);
      expect(find.textContaining('Videos (1)'), findsOneWidget);
      expect(find.textContaining('Audio (1)'), findsOneWidget);

      // Switch filter to "Videos (1)"
      await tester.tap(find.textContaining('Videos (1)'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Distress Video 1'), findsOneWidget);
      expect(find.text('Voice Note 1'), findsNothing);

      // Switch filter to "Audio (1)"
      await tester.tap(find.textContaining('Audio (1)'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Distress Video 1'), findsNothing);
      expect(find.text('Voice Note 1'), findsOneWidget);
    });

    testWidgets('Tapping delete button shows confirmation dialog',
        (WidgetTester tester) async {
      final service = RecordingStorageService.instance;

      await tester.runAsync(() async {
        final vFile = File('${tempDir.path}/test_v.mp4');
        vFile.writeAsStringSync('vid');
        await service.saveVideoRecording(
          xFile: vFile.path,
          durationSeconds: 10,
          customTitle: 'Video to Delete',
        );
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: RecordingHistoryScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Video to Delete'), findsOneWidget);

      // Tap delete icon
      await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Delete Recording'), findsOneWidget);
      expect(find.textContaining('Are you sure you want to permanently delete'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      // Tap Cancel to dismiss
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Delete Recording'), findsNothing);
      expect(find.text('Video to Delete'), findsOneWidget);
    });

    testWidgets('VideoPlayerScreen displays error UI when file is missing without crashing',
        (WidgetTester tester) async {
      final missingRec = RecordingModel(
        id: 'missing_123',
        title: 'Missing Video',
        filePath: '/non_existent_path/video.mp4',
        type: RecordingType.video,
        createdAt: DateTime(2026, 1, 1),
        durationSeconds: 10,
        fileSizeBytes: 1024,
        triggerReason: 'Emergency Shield',
      );

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: VideoPlayerScreen(recording: missingRec),
          ),
        );
        // Allow async file check to complete
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      expect(find.text('Playback Error'), findsOneWidget);
      expect(find.textContaining('Video file does not exist'), findsOneWidget);
      expect(find.text('Retry Playback'), findsOneWidget);
    });

    testWidgets('AudioPlayerSheet displays error UI when file is missing without crashing',
        (WidgetTester tester) async {
      final missingAudio = RecordingModel(
        id: 'missing_aud_123',
        title: 'Missing Audio',
        filePath: '/non_existent_path/audio.m4a',
        type: RecordingType.audio,
        createdAt: DateTime(2026, 1, 1),
        durationSeconds: 15,
        fileSizeBytes: 2048,
        triggerReason: 'Manual Audio Note',
      );

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AudioPlayerSheet(recording: missingAudio),
            ),
          ),
        );
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      expect(find.text('Missing Audio'), findsOneWidget);
      expect(find.textContaining('Audio file does not exist'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });
  });
}
