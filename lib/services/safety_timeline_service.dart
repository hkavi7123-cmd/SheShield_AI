import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../smart_sos_service.dart';
import '../ai_risk_engine.dart';

/// A single recorded event in the Safety Timeline.
class SafetyTimelineEvent {
  final int riskScore;
  final String riskLevelName;
  final String smartSosTitle;
  final SmartSosLevel smartSosLevel;
  final String message;
  final List<String> detectedSignals;
  final DateTime timestamp;

  const SafetyTimelineEvent({
    required this.riskScore,
    required this.riskLevelName,
    required this.smartSosTitle,
    required this.smartSosLevel,
    required this.message,
    required this.detectedSignals,
    required this.timestamp,
  });

  // -------------------------------------------------------------------------
  // SERIALIZATION
  // -------------------------------------------------------------------------

  Map<String, dynamic> toJson() {
    return {
      'riskScore': riskScore,
      'riskLevelName': riskLevelName,
      'smartSosTitle': smartSosTitle,
      'smartSosLevel': smartSosLevel.index,
      'message': message,
      'detectedSignals': detectedSignals,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory SafetyTimelineEvent.fromJson(Map<String, dynamic> json) {
    return SafetyTimelineEvent(
      riskScore: json['riskScore'] as int? ?? 0,
      riskLevelName: json['riskLevelName'] as String? ?? 'SAFE',
      smartSosTitle: json['smartSosTitle'] as String? ?? 'MONITORING',
      smartSosLevel: SmartSosLevel
          .values[json['smartSosLevel'] as int? ?? 0],
      message: json['message'] as String? ?? '',
      detectedSignals: (json['detectedSignals'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      timestamp: DateTime.tryParse(
              json['timestamp'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Singleton service that records AI risk-level changes into a persistent
/// Safety Timeline.
///
/// It listens to [SmartSosService] for state changes and records a new
/// timeline event **only when the Smart SOS level actually changes**,
/// avoiding duplicate entries for repeated notifications at the same level.
class SafetyTimelineService extends ChangeNotifier {
  // ---------------------------------------------------------------------------
  // SINGLETON
  // ---------------------------------------------------------------------------

  static final SafetyTimelineService instance =
      SafetyTimelineService._internal();

  SafetyTimelineService._internal();

  // ---------------------------------------------------------------------------
  // STATE
  // ---------------------------------------------------------------------------

  static const String _storageKey = 'safety_timeline_events';

  /// Maximum number of events kept in the timeline.
  static const int maxEvents = 200;

  List<SafetyTimelineEvent> _events = [];

  /// The last recorded Smart SOS level, used to detect actual level changes.
  SmartSosLevel? _lastRecordedLevel;

  /// All recorded timeline events, newest first.
  List<SafetyTimelineEvent> get events =>
      List.unmodifiable(_events);

  int get eventCount => _events.length;

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  /// Must be called once at app startup (after SharedPreferences is ready).
  Future<void> init() async {
    await _loadFromDisk();

    // Start listening to Smart SOS changes.
    SmartSosService.instance.addListener(_onSmartSosChanged);

    debugPrint(
      "SafetyTimeline → Initialized with ${_events.length} saved events.",
    );
  }

  // ---------------------------------------------------------------------------
  // SMART SOS LISTENER
  // ---------------------------------------------------------------------------

  void _onSmartSosChanged() {
    final SmartSosResult result = SmartSosService.instance.result;
    final AIRiskResult riskResult = AIRiskEngine.instance.result;

    // Only record when the Smart SOS level actually changes.
    if (_lastRecordedLevel == result.level) return;

    _lastRecordedLevel = result.level;

    final event = SafetyTimelineEvent(
      riskScore: result.riskScore,
      riskLevelName: riskResult.title,
      smartSosTitle: result.title,
      smartSosLevel: result.level,
      message: result.message,
      detectedSignals: riskResult.detectedSignals,
      timestamp: DateTime.now(),
    );

    _events.insert(0, event);

    // Trim to maximum size.
    if (_events.length > maxEvents) {
      _events = _events.sublist(0, maxEvents);
    }

    _saveToDisk();

    notifyListeners();

    debugPrint(
      "SafetyTimeline → Recorded: "
      "${event.smartSosTitle} (Score: ${event.riskScore})",
    );
  }

  // ---------------------------------------------------------------------------
  // MANUAL RECORDING (for manual SOS, etc.)
  // ---------------------------------------------------------------------------

  /// Records a manual event into the timeline (e.g. Manual SOS triggered).
  void recordManualEvent({
    required int riskScore,
    required String title,
    required String message,
    SmartSosLevel level = SmartSosLevel.emergency,
    List<String> signals = const [],
  }) {
    final event = SafetyTimelineEvent(
      riskScore: riskScore,
      riskLevelName: title,
      smartSosTitle: title,
      smartSosLevel: level,
      message: message,
      detectedSignals: signals,
      timestamp: DateTime.now(),
    );

    _events.insert(0, event);

    if (_events.length > maxEvents) {
      _events = _events.sublist(0, maxEvents);
    }

    _saveToDisk();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // CLEAR
  // ---------------------------------------------------------------------------

  Future<void> clearTimeline() async {
    _events.clear();
    _lastRecordedLevel = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);

    notifyListeners();

    debugPrint("SafetyTimeline → Cleared.");
  }

  // ---------------------------------------------------------------------------
  // PERSISTENCE
  // ---------------------------------------------------------------------------

  Future<void> _loadFromDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> raw =
          prefs.getStringList(_storageKey) ?? [];

      _events = raw.map((jsonStr) {
        final map = jsonDecode(jsonStr) as Map<String, dynamic>;
        return SafetyTimelineEvent.fromJson(map);
      }).toList();

      // Set the last recorded level to the most recent event level
      // so we don't re-record duplicates after a restart.
      if (_events.isNotEmpty) {
        _lastRecordedLevel = _events.first.smartSosLevel;
      }
    } catch (e) {
      debugPrint("SafetyTimeline → Load error: $e");
      _events = [];
    }
  }

  Future<void> _saveToDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> raw = _events.map((e) {
        return jsonEncode(e.toJson());
      }).toList();

      await prefs.setStringList(_storageKey, raw);
    } catch (e) {
      debugPrint("SafetyTimeline → Save error: $e");
    }
  }

  // ---------------------------------------------------------------------------
  // DISPOSE
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    SmartSosService.instance.removeListener(_onSmartSosChanged);
    super.dispose();
  }
}
