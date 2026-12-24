import 'dart:convert';

/// Media type of a saved safety recording.
enum RecordingType {
  audio,
  video;

  String get label {
    switch (this) {
      case RecordingType.audio:
        return "Audio";
      case RecordingType.video:
        return "Video";
    }
  }
}

/// Represents a locally saved emergency audio or video recording.
class RecordingModel {
  final String id;
  final String title;
  final String filePath;
  final RecordingType type;
  final DateTime createdAt;
  final int durationSeconds;
  final int fileSizeBytes;
  final String triggerReason;

  const RecordingModel({
    required this.id,
    required this.title,
    required this.filePath,
    required this.type,
    required this.createdAt,
    required this.durationSeconds,
    required this.fileSizeBytes,
    required this.triggerReason,
  });

  /// Human-friendly duration string (e.g. "01:24" or "00:08").
  String get formattedDuration {
    final mins = (durationSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (durationSeconds % 60).toString().padLeft(2, '0');
    return "$mins:$secs";
  }

  /// Formatted date string (e.g. "Oct 14, 2026 • 09:45 AM").
  String get formattedDate {
    final year = createdAt.year;
    final month = _monthName(createdAt.month);
    final day = createdAt.day.toString().padLeft(2, '0');
    final hour = createdAt.hour > 12
        ? createdAt.hour - 12
        : (createdAt.hour == 0 ? 12 : createdAt.hour);
    final minute = createdAt.minute.toString().padLeft(2, '0');
    final period = createdAt.hour >= 12 ? "PM" : "AM";
    return "$month $day, $year • $hour:$minute $period";
  }

  /// Formatted human-readable file size (e.g. "3.4 MB" or "450 KB").
  String get formattedSize {
    if (fileSizeBytes <= 0) return "Unknown size";
    if (fileSizeBytes < 1024) return "$fileSizeBytes B";
    if (fileSizeBytes < 1024 * 1024) {
      return "${(fileSizeBytes / 1024).toStringAsFixed(1)} KB";
    }
    return "${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB";
  }

  static String _monthName(int month) {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ];
    if (month >= 1 && month <= 12) {
      return months[month - 1];
    }
    return "Unknown";
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'filePath': filePath,
      'type': type.name,
      'createdAt': createdAt.toIso8601String(),
      'durationSeconds': durationSeconds,
      'fileSizeBytes': fileSizeBytes,
      'triggerReason': triggerReason,
    };
  }

  factory RecordingModel.fromMap(Map<String, dynamic> map) {
    return RecordingModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? 'Safety Recording',
      filePath: map['filePath'] as String? ?? '',
      type: (map['type'] as String?) == 'video'
          ? RecordingType.video
          : RecordingType.audio,
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.now(),
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ?? 0,
      triggerReason: map['triggerReason'] as String? ?? 'Manual Recording',
    );
  }

  String toJson() => jsonEncode(toMap());

  factory RecordingModel.fromJson(String source) =>
      RecordingModel.fromMap(jsonDecode(source) as Map<String, dynamic>);

  RecordingModel copyWith({
    String? id,
    String? title,
    String? filePath,
    RecordingType? type,
    DateTime? createdAt,
    int? durationSeconds,
    int? fileSizeBytes,
    String? triggerReason,
  }) {
    return RecordingModel(
      id: id ?? this.id,
      title: title ?? this.title,
      filePath: filePath ?? this.filePath,
      type: type ?? this.type,
      createdAt: createdAt ?? this.createdAt,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      triggerReason: triggerReason ?? this.triggerReason,
    );
  }
}
