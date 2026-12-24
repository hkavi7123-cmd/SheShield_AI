import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai_risk_engine.dart';
import 'connectivity_service.dart';
import 'safety_event_model.dart';
import 'smart_sos_service.dart';

class SafetyHistoryService extends ChangeNotifier {
  static final SafetyHistoryService instance = SafetyHistoryService._internal();
  SafetyHistoryService._internal();

  static const int queryLimit = 50;
  static const int _deduplicationWindowSeconds = 30;
  static const int _maxPendingEvents = 200;
  List<SafetyEvent> _events = [];
  SmartSosLevel? _lastRecordedSosLevel;
  final Map<SafetyEventType, DateTime> _lastEventTimestamps = {};
  bool _isLoading = false;
  bool _syncing = false;
  bool _syncRequested = false;
  Future<void> _queueTail = Future<void>.value();
  String? _activeUserId;
  StreamSubscription<User?>? _authSubscription;
  VoidCallback? _connectivityListener;

  String? get _currentUserIdSafely {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  List<SafetyEvent> get events => List.unmodifiable(_events);
  int get eventCount => _events.length;
  bool get isLoading => _isLoading;

  Future<void> initialize() async {
    if (_authSubscription != null) return;
    try {
      _activeUserId = _currentUserIdSafely;
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
        final nextId = user?.uid;
        if (_activeUserId != nextId) {
          _activeUserId = nextId;
          _events = [];
          notifyListeners();
          unawaited(getRecentEvents());
        }
        if (nextId != null) unawaited(syncPendingEvents());
      });
    } catch (_) {}
    _connectivityListener = () {
      if (!ConnectivityService.instance.isOffline) {
        unawaited(syncPendingEvents());
      }
    };
    ConnectivityService.instance.addListener(_connectivityListener!);
    unawaited(getRecentEvents());
  }

  String _pendingKey(String? uid) => 'safety_timeline_pending_${uid ?? 'unassigned'}';

  Future<T> _withQueueLock<T>(Future<T> Function() action) async {
    final previous = _queueTail;
    final release = Completer<void>();
    _queueTail = release.future;
    await previous;
    try {
      return await action();
    } finally {
      release.complete();
    }
  }

  CollectionReference<Map<String, dynamic>> _eventsCollection(String userId) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('safety_events');
  }

  Future<List<SafetyEvent>> _readPending(String? uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_pendingKey(uid));
      if (text == null) return [];
      final data = jsonDecode(text);
      if (data is! List) return [];
      return data.whereType<Map>().map((row) => SafetyEvent.fromLocalMap(
            Map<String, dynamic>.from(row),
          )).where((event) => event.userId == uid).toList();
    } catch (error) {
      debugPrint('SafetyHistory local read error: $error');
      return [];
    }
  }

  Future<void> _writePending(String? uid, List<SafetyEvent> events) async {
    final bounded = events.length > _maxPendingEvents
        ? events.sublist(events.length - _maxPendingEvents)
        : events;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _pendingKey(uid),
        jsonEncode(bounded.map((event) => event.toLocalMap()).toList()),
      );
    } catch (error) {
      debugPrint('SafetyHistory local write error: $error');
    }
  }

  Future<void> _enqueue(SafetyEvent event) async {
    await _withQueueLock(() async {
      final pending = await _readPending(event.userId);
      if (pending.any((item) => item.eventId == event.eventId)) return;
      pending.add(event);
      await _writePending(event.userId, pending);
    });
  }

  Future<void> _removePending(String? uid, String id) async {
    await _withQueueLock(() async {
      final pending = await _readPending(uid);
      pending.removeWhere((event) => event.eventId == id);
      await _writePending(uid, pending);
    });
  }

  Future<void> syncPendingEvents() async {
    if (_syncing) {
      _syncRequested = true;
      return;
    }
    if (ConnectivityService.instance.isOffline) return;
    final uid = _currentUserIdSafely;
    if (uid == null) return;
    _syncing = true;
    try {
      final pending = await _readPending(uid);
      final collection = _eventsCollection(uid);
      for (final event in pending) {
        if (_currentUserIdSafely != uid) return;
        try {
          await collection.doc(event.eventId)
              .set(event.toFirestoreMap())
              .timeout(const Duration(seconds: 8));
          if (_currentUserIdSafely != uid) return;
          await _removePending(uid, event.eventId);
        } catch (error) {
          debugPrint('SafetyHistory sync pending: $error');
          break;
        }
      }
      if (_activeUserId == uid) await getRecentEvents();
    } finally {
      _syncing = false;
      final nextUid = _currentUserIdSafely;
      final shouldRetryForNewAccount = nextUid != null && nextUid != uid;
      final shouldRunQueuedRequest = _syncRequested;
      _syncRequested = false;
      if (shouldRetryForNewAccount || shouldRunQueuedRequest) {
        unawaited(syncPendingEvents());
      }
    }
  }

  Future<void> addEvent({
    required SafetyEventType eventType,
    required String title,
    required String description,
    int riskScore = 0,
    String riskLevel = 'SAFE',
    List<String> detectedSignals = const [],
  }) async {
    if (_isSosLevelEvent(eventType)) {
      final level = _eventTypeToSosLevel(eventType);
      if (_lastRecordedSosLevel == level) return;
      _lastRecordedSosLevel = level;
    }
    final now = DateTime.now();
    final last = _lastEventTimestamps[eventType];
    if (last != null && now.difference(last).inSeconds < _deduplicationWindowSeconds) {
      return;
    }
    _lastEventTimestamps[eventType] = now;
    final uid = _currentUserIdSafely;
    final event = SafetyEvent(
      userId: uid,
      eventType: eventType,
      title: title,
      description: description,
      riskScore: riskScore,
      riskLevel: riskLevel,
      detectedSignals: detectedSignals,
      timestamp: now,
    );
    await _enqueue(event);
    if (_activeUserId == uid) {
      _events.removeWhere((item) => item.eventId == event.eventId);
      _events.insert(0, event);
      notifyListeners();
    }
    if (uid != null) await syncPendingEvents();
  }

  Future<List<SafetyEvent>> getRecentEvents({int limit = queryLimit}) async {
    final uid = _currentUserIdSafely;
    final pending = await _readPending(uid);
    final collection = uid == null ? null : _eventsCollection(uid);
    if (collection == null) {
      _events = pending.take(limit).toList();
      notifyListeners();
      return _events;
    }
    _isLoading = true;
    notifyListeners();
    try {
      final snapshot = await collection
          .orderBy('serverTimestamp', descending: true)
          .limit(limit)
          .get()
          .timeout(const Duration(seconds: 8));
      if (_currentUserIdSafely != uid) {
        _isLoading = false;
        notifyListeners();
        return _events;
      }
      final combined = <String, SafetyEvent>{
        for (final doc in snapshot.docs)
          doc.id: SafetyEvent.fromFirestore(doc),
        for (final event in pending) event.eventId: event,
      };
      _events = combined.values.toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      if (_events.length > limit) _events = _events.take(limit).toList();
    } catch (error) {
      debugPrint('SafetyHistory Firestore read error: $error');
      if (_activeUserId == uid &&
          _currentUserIdSafely == uid) {
        final combined = <String, SafetyEvent>{
          for (final event in _events) event.eventId: event,
          for (final event in pending) event.eventId: event,
        };
        _events = combined.values.toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      }
    }
    _isLoading = false;
    notifyListeners();
    return _events;
  }

  Future<void> deleteEvent(String eventId) async {
    final uid = _currentUserIdSafely;
    await _removePending(uid, eventId);
    _events.removeWhere((event) => event.eventId == eventId);
    notifyListeners();
    final collection = uid == null ? null : _eventsCollection(uid);
    if (collection == null) return;
    try {
      await collection.doc(eventId).delete();
    } catch (error) {
      debugPrint('SafetyHistory delete error: $error');
    }
  }

  Future<void> clearHistory() async {
    final uid = _currentUserIdSafely;
    await _withQueueLock(() => _writePending(uid, []));
    _events.clear();
    _lastRecordedSosLevel = null;
    _lastEventTimestamps.clear();
    notifyListeners();
    final collection = uid == null ? null : _eventsCollection(uid);
    if (collection == null) return;
    try {
      final snapshot = await collection.get();
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (error) {
      debugPrint('SafetyHistory clear error: $error');
    }
  }

  void recordSmartSosEvent(SmartSosResult result) {
    final risk = AIRiskEngine.instance.result;
    final SafetyEventType type;
    final String title;
    switch (result.level) {
      case SmartSosLevel.monitoring:
        type = SafetyEventType.safeMonitoring;
        title = 'Safe Monitoring';
      case SmartSosLevel.warning:
        type = SafetyEventType.smartSosWarning;
        title = 'Smart SOS WARNING';
      case SmartSosLevel.prepare:
        type = SafetyEventType.smartSosPrepare;
        title = 'Smart SOS PREPARE';
      case SmartSosLevel.emergency:
        type = SafetyEventType.smartSosEmergency;
        title = 'Smart SOS EMERGENCY';
    }
    unawaited(addEvent(
      eventType: type,
      title: title,
      description: result.message,
      riskScore: result.riskScore,
      riskLevel: risk.title,
      detectedSignals: risk.detectedSignals,
    ));
  }

  void recordManualSos() => addEvent(
        eventType: SafetyEventType.manualSosTriggered,
        title: 'Manual SOS Triggered',
        description: 'User manually activated the emergency SOS.',
        riskScore: 100,
        riskLevel: 'EMERGENCY',
      );

  void recordSosCancelled() {
    final risk = AIRiskEngine.instance.result;
    addEvent(
      eventType: SafetyEventType.sosCancelled,
      title: 'SOS Cancelled',
      description: 'User resolved or cancelled the active SOS.',
      riskScore: risk.score,
      riskLevel: risk.title,
    );
  }

  void recordEscapeModeActivated() => addEvent(
        eventType: SafetyEventType.emergencyEscapeActivated,
        title: 'Emergency Escape Mode',
        description: 'Emergency Escape Mode was activated.',
        riskScore: 100,
        riskLevel: 'EMERGENCY',
      );

  bool _isSosLevelEvent(SafetyEventType type) =>
      type == SafetyEventType.safeMonitoring ||
      type == SafetyEventType.smartSosWarning ||
      type == SafetyEventType.smartSosPrepare ||
      type == SafetyEventType.smartSosEmergency;

  SmartSosLevel _eventTypeToSosLevel(SafetyEventType type) {
    switch (type) {
      case SafetyEventType.smartSosWarning:
        return SmartSosLevel.warning;
      case SafetyEventType.smartSosPrepare:
        return SmartSosLevel.prepare;
      case SafetyEventType.smartSosEmergency:
        return SmartSosLevel.emergency;
      default:
        return SmartSosLevel.monitoring;
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    if (_connectivityListener != null) {
      ConnectivityService.instance.removeListener(_connectivityListener!);
    }
    super.dispose();
  }
}
