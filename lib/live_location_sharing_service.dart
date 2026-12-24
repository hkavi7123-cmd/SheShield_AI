import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'emergency_contact.dart';
import 'nearby_help_service.dart';
import 'safety_history_service.dart';
import 'safety_event_model.dart';

/// Status of a live location sharing session.
enum LiveSharingStatus {
  /// No active sharing session.
  inactive,

  /// Session is initializing (acquiring GPS, creating Firestore doc).
  starting,

  /// Session is actively sharing location.
  active,

  /// Session is being stopped.
  stopping,

  /// Session failed to start due to an error.
  error,
}

/// Immutable snapshot representing the current live sharing state.
class LiveSharingSnapshot {
  final LiveSharingStatus status;
  final String? sessionId;
  final DateTime? startedAt;
  final DateTime? lastUpdatedAt;
  final double? latitude;
  final double? longitude;
  final String? address;
  final double speedKmh;
  final List<EmergencyContact> selectedContacts;
  final String? errorMessage;

  const LiveSharingSnapshot({
    required this.status,
    this.sessionId,
    this.startedAt,
    this.lastUpdatedAt,
    this.latitude,
    this.longitude,
    this.address,
    this.speedKmh = 0.0,
    this.selectedContacts = const [],
    this.errorMessage,
  });

  factory LiveSharingSnapshot.initial() {
    return const LiveSharingSnapshot(status: LiveSharingStatus.inactive);
  }

  /// Duration since session started.
  Duration get sessionDuration {
    if (startedAt == null) return Duration.zero;
    return DateTime.now().difference(startedAt!);
  }

  /// Human-readable session duration.
  String get sessionDurationText {
    final d = sessionDuration;
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m ${seconds}s';
    }
    if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }
    return '${seconds}s';
  }

  /// Human-readable time since last update.
  String get lastUpdateAgoText {
    if (lastUpdatedAt == null) return 'Never';
    final diff = DateTime.now().difference(lastUpdatedAt!);
    if (diff.inSeconds < 5) return 'Just now';
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    return '${diff.inHours}h ago';
  }

  bool get isActive => status == LiveSharingStatus.active;

  bool get isInactive => status == LiveSharingStatus.inactive;
}

/// Singleton service that manages Trusted Contacts Live Location Sharing.
///
/// Features:
/// - Creates a Firestore session document under `users/{userId}/location_sessions/`
/// - Streams GPS position updates at a reasonable interval
/// - Sends a one-time notification SMS to selected contacts
/// - Records events to the Safety Timeline
/// - Handles errors, permissions, and cleanup
///
/// Safety rules:
/// - Never starts tracking without explicit user action
/// - Sends SMS notification only once per session
/// - Does not auto-trigger police calls or repeated SMS
/// - Does not interfere with existing SOS/Guardian/SafeZone flows
class LiveLocationSharingService extends ChangeNotifier {
  // ---------------------------------------------------------------------------
  // SINGLETON
  // ---------------------------------------------------------------------------

  static final LiveLocationSharingService instance =
      LiveLocationSharingService._internal();

  LiveLocationSharingService._internal();

  // ---------------------------------------------------------------------------
  // CONFIGURATION
  // ---------------------------------------------------------------------------

  /// Minimum distance (meters) between GPS updates written to Firestore.
  static const int _distanceFilterMeters = 15;

  /// Minimum interval (seconds) between Firestore location writes.
  static const int _minUpdateIntervalSeconds = 15;

  static const int maxSelectedContacts = 5;

  // ---------------------------------------------------------------------------
  // STATE
  // ---------------------------------------------------------------------------

  LiveSharingSnapshot _snapshot = LiveSharingSnapshot.initial();

  LiveSharingSnapshot get snapshot => _snapshot;

  StreamSubscription<Position>? _positionSubscription;

  /// Timestamp of the last successful Firestore write.
  DateTime _lastFirestoreWriteTime = DateTime.fromMillisecondsSinceEpoch(0);

  /// Guard: ensures SMS is sent only once per session.
  bool _notificationSmsSent = false;

  String _sessionPreferenceKey(String userId) =>
      'live_location_session_$userId';

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  bool get isSharing => _snapshot.isActive;

  LiveSharingStatus get status => _snapshot.status;

  // ---------------------------------------------------------------------------
  // FIRESTORE REFERENCE
  // ---------------------------------------------------------------------------

  /// Returns the Firestore collection reference for the current user's
  /// location sessions. Returns null if the user is not authenticated.
  CollectionReference<Map<String, dynamic>>? _sessionsCollection() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('location_sessions');
  }

  // ---------------------------------------------------------------------------
  // START SHARING
  // ---------------------------------------------------------------------------

  /// Starts a live location sharing session.
  ///
  /// [contacts] must contain at least one contact.
  ///
  /// Flow:
  /// 1. Validate authentication and GPS availability
  /// 2. Get current position
  /// 3. Create Firestore session document
  /// 4. Start GPS position stream
  /// 5. Send one-time SMS notification to selected contacts
  /// 6. Record SafetyEvent
  Future<bool> startSharing({required List<EmergencyContact> contacts}) async {
    if (_snapshot.isActive ||
        _snapshot.status == LiveSharingStatus.starting ||
        _snapshot.status == LiveSharingStatus.stopping ||
        _snapshot.sessionId != null) {
      debugPrint('LiveSharing → Already sharing or starting.');
      return false;
    }

    // Close this device's prior session before opening another one.
    await cleanupStaleSessions();
    if (_snapshot.sessionId != null) return false;

    if (contacts.isEmpty) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Please select at least one trusted contact.',
      );
      return false;
    }
    if (contacts.length > maxSelectedContacts ||
        contacts.map((contact) => contact.id).toSet().length !=
            contacts.length) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Select up to $maxSelectedContacts different contacts.',
      );
      return false;
    }

    _updateSnapshot(
      status: LiveSharingStatus.starting,
      selectedContacts: contacts,
      errorMessage: null,
    );

    // -----------------------------------------------------------------------
    // 1. AUTH CHECK
    // -----------------------------------------------------------------------

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'You must be logged in to share your location.',
      );
      return false;
    }

    // -----------------------------------------------------------------------
    // 2. GPS PERMISSION CHECK
    // -----------------------------------------------------------------------

    bool locationEnabled;
    try {
      locationEnabled = await Geolocator.isLocationServiceEnabled();
    } catch (e) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Could not check GPS availability: $e',
      );
      return false;
    }
    if (!locationEnabled) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Location / GPS is turned off. Please enable it.',
      );
      return false;
    }

    LocationPermission permission;
    try {
      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
    } catch (e) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Could not request location permission: $e',
      );
      return false;
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: permission == LocationPermission.deniedForever
            ? 'Location permission is permanently denied. Enable it in app '
                  'settings to share your location.'
            : 'Location permission is required to share your location.',
      );
      return false;
    }

    // -----------------------------------------------------------------------
    // 3. GET INITIAL POSITION
    // -----------------------------------------------------------------------

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (e) {
      debugPrint('LiveSharing → getCurrentPosition error: $e');
      try {
        position = await Geolocator.getLastKnownPosition();
      } catch (_) {}
    }

    if (position == null) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Unable to acquire GPS position. Please try again.',
      );
      return false;
    }

    // Reverse geocode the initial position.
    String address = '';
    try {
      address = await NearbyHelpService.getAddressFromCoordinates(
        position.latitude,
        position.longitude,
      );
    } catch (_) {}

    // -----------------------------------------------------------------------
    // 4. CREATE FIRESTORE SESSION
    // -----------------------------------------------------------------------

    final collection = _sessionsCollection();
    if (collection == null) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Firestore unavailable.',
      );
      return false;
    }

    final now = DateTime.now();

    final docRef = collection.doc();
    final sessionId = docRef.id;
    final sessionData = <String, dynamic>{
      'sessionId': sessionId,
      'userId': user.uid,
      'latitude': position.latitude,
      'longitude': position.longitude,
      'startedAt': Timestamp.fromDate(now),
      'updatedAt': FieldValue.serverTimestamp(),
      'isActive': true,
      'selectedContactIds': contacts.map((c) => c.id).toList(),
    };

    try {
      await docRef.set(sessionData);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionPreferenceKey(user.uid), sessionId);
    } catch (e) {
      debugPrint('LiveSharing → Firestore create error: $e');
      try {
        await docRef.update({
          'isActive': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Failed to create sharing session. Please try again.',
      );
      return false;
    }

    // -----------------------------------------------------------------------
    // 5. START GPS STREAM
    // -----------------------------------------------------------------------

    _lastFirestoreWriteTime = now;
    _notificationSmsSent = false;

    try {
      await _positionSubscription?.cancel();
      _positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: _distanceFilterMeters,
            ),
          ).listen(
            _onPositionUpdate,
            onError: (e) {
              debugPrint('LiveSharing GPS stream error: $e');
              _updateSnapshot(
                status: LiveSharingStatus.error,
                errorMessage:
                    'Location updates stopped. Check location settings '
                    'and restart sharing.',
              );
            },
          );
    } catch (e) {
      final sessionClosed = await _closeSessionDocument(collection, sessionId);
      if (sessionClosed) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_sessionPreferenceKey(user.uid));
      } else {
        _snapshot = LiveSharingSnapshot(
          status: LiveSharingStatus.error,
          sessionId: sessionId,
          selectedContacts: List.unmodifiable(contacts),
          errorMessage:
              'GPS tracking could not start and Firebase could not '
              'confirm the session ended. Retry ending the session.',
        );
        notifyListeners();
        return false;
      }
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage: 'Could not start GPS tracking: $e',
      );
      return false;
    }

    // Update snapshot to active.
    _snapshot = LiveSharingSnapshot(
      status: LiveSharingStatus.active,
      sessionId: sessionId,
      startedAt: now,
      lastUpdatedAt: now,
      latitude: position.latitude,
      longitude: position.longitude,
      address: address,
      speedKmh: position.speed >= 0 ? position.speed * 3.6 : 0.0,
      selectedContacts: List.unmodifiable(contacts),
    );

    notifyListeners();

    debugPrint(
      'LiveSharing → Session started: $sessionId '
      '(${contacts.length} contact(s))',
    );

    // -----------------------------------------------------------------------
    // 6. SEND ONE-TIME SMS NOTIFICATION
    // -----------------------------------------------------------------------

    final notificationFuture = _sendNotificationSms(
      contacts: contacts,
      latitude: position.latitude,
      longitude: position.longitude,
      address: address,
    );
    notificationFuture.then((sentCount) {
      if (sentCount < contacts.length && _snapshot.isActive) {
        _updateSnapshot(
          errorMessage: sentCount == 0
              ? 'Sharing is active, but SMS notification could not be confirmed.'
              : 'Sharing is active; SMS was confirmed for $sentCount of '
                    '${contacts.length} contacts.',
        );
      }
    });

    // -----------------------------------------------------------------------
    // 7. RECORD SAFETY EVENT
    // -----------------------------------------------------------------------

    SafetyHistoryService.instance.addEvent(
      eventType: SafetyEventType.locationSharingStarted,
      title: 'Live Sharing Started',
      description:
          'Live location sharing started with '
          '${contacts.length} trusted contact(s).',
      riskScore: 0,
      riskLevel: 'SAFE',
      detectedSignals: ['${contacts.length} selected trusted contacts'],
    );

    return true;
  }

  // ---------------------------------------------------------------------------
  // STOP SHARING
  // ---------------------------------------------------------------------------

  /// Stops the current live location sharing session.
  Future<bool> stopSharing() async {
    final sessionId = _snapshot.sessionId;
    if (sessionId == null) return true;

    _updateSnapshot(status: LiveSharingStatus.stopping);

    // Cancel GPS stream.
    await _positionSubscription?.cancel();
    _positionSubscription = null;

    // Update Firestore session to inactive.
    final user = FirebaseAuth.instance.currentUser;
    final collection = _sessionsCollection();
    if (user == null || collection == null) {
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage:
            'Tracking stopped on this device, but the Firebase '
            'session could not be confirmed as stopped. Sign in and retry.',
      );
      return false;
    }
    try {
      await collection.doc(sessionId).update({
        'isActive': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sessionPreferenceKey(user.uid));
    } catch (e) {
      debugPrint('LiveSharing Firestore stop error: $e');
      _updateSnapshot(
        status: LiveSharingStatus.error,
        errorMessage:
            'Tracking stopped on this device, but Firebase could '
            'not confirm the session ended. Check your network and retry.',
      );
      return false;
    }

    // Record Safety Event.
    final duration = _snapshot.sessionDurationText;

    SafetyHistoryService.instance.addEvent(
      eventType: SafetyEventType.locationSharingStopped,
      title: 'Live Sharing Stopped',
      description: 'Live location sharing stopped after $duration.',
      riskScore: 0,
      riskLevel: 'SAFE',
    );

    // Reset state.
    _snapshot = LiveSharingSnapshot.initial();
    _notificationSmsSent = false;

    notifyListeners();

    debugPrint('LiveSharing → Session stopped.');
    return true;
  }

  // ---------------------------------------------------------------------------
  // GPS POSITION UPDATE HANDLER
  // ---------------------------------------------------------------------------

  void _onPositionUpdate(Position position) {
    if (!_snapshot.isActive) return;

    final now = DateTime.now();

    // Throttle: skip if less than minimum interval since last Firestore write.
    if (now.difference(_lastFirestoreWriteTime).inSeconds <
        _minUpdateIntervalSeconds) {
      return;
    }

    _lastFirestoreWriteTime = now;

    final double speedKmh = position.speed >= 0 ? position.speed * 3.6 : 0.0;

    // Update Firestore in background (fire-and-forget).
    _updateFirestoreLocation(
      latitude: position.latitude,
      longitude: position.longitude,
    ).then((updated) {
      if (updated && _snapshot.isActive) {
        _reverseGeocodeAndUpdate(
          position.latitude,
          position.longitude,
          speedKmh,
          now,
        );
      }
    });
  }

  Future<void> _reverseGeocodeAndUpdate(
    double latitude,
    double longitude,
    double speedKmh,
    DateTime updateTime,
  ) async {
    String address = _snapshot.address ?? '';
    try {
      address = await NearbyHelpService.getAddressFromCoordinates(
        latitude,
        longitude,
      );
    } catch (_) {}

    if (!_snapshot.isActive) return;

    _snapshot = LiveSharingSnapshot(
      status: LiveSharingStatus.active,
      sessionId: _snapshot.sessionId,
      startedAt: _snapshot.startedAt,
      lastUpdatedAt: updateTime,
      latitude: latitude,
      longitude: longitude,
      address: address,
      speedKmh: speedKmh,
      selectedContacts: _snapshot.selectedContacts,
    );

    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // FIRESTORE UPDATE
  // ---------------------------------------------------------------------------

  Future<bool> _updateFirestoreLocation({
    required double latitude,
    required double longitude,
  }) async {
    final sessionId = _snapshot.sessionId;
    if (sessionId == null) return false;

    final collection = _sessionsCollection();
    if (collection == null) return false;

    try {
      await collection.doc(sessionId).update({
        'latitude': latitude,
        'longitude': longitude,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      debugPrint('LiveSharing → Firestore update error: $e');
      _updateSnapshot(
        status: LiveSharingStatus.active,
        errorMessage:
            'Location update could not reach Firebase. The last '
            'confirmed location is still shown.',
      );
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // ONE-TIME SMS NOTIFICATION
  // ---------------------------------------------------------------------------

  /// Sends a one-time SMS to the selected contacts with the current location.
  ///
  /// Uses the existing [NearbyHelpService.sendEmergencySms] method.
  /// The SMS is sent only once — the [_notificationSmsSent] flag prevents
  /// duplicate sends.
  Future<int> _sendNotificationSms({
    required List<EmergencyContact> contacts,
    required double latitude,
    required double longitude,
    required String address,
  }) async {
    if (_notificationSmsSent) return 0;
    _notificationSmsSent = true;

    PermissionStatus permission;
    try {
      permission = await Permission.sms.request();
    } catch (e) {
      debugPrint('LiveSharing SMS permission error: $e');
      return 0;
    }
    if (!permission.isGranted) return 0;

    final message = NearbyHelpService.formatEmergencyMessage(
      lat: latitude,
      lng: longitude,
      address: address,
      customNote:
          '📍 LIVE LOCATION SHARING — SheShield AI\n'
          'I am sharing my live location with you for safety.',
    );

    int sentCount = 0;

    for (final contact in contacts) {
      if (contact.phone.isEmpty) continue;

      try {
        final sent = await NearbyHelpService.sendEmergencySms(
          phone: contact.phone,
          message: message,
        );
        if (sent) sentCount++;
      } catch (e) {
        debugPrint('LiveSharing → SMS send error for ${contact.name}: $e');
      }
    }

    debugPrint(
      'LiveSharing → Notification SMS sent to $sentCount/${contacts.length} '
      'contact(s).',
    );
    return sentCount;
  }

  // ---------------------------------------------------------------------------
  // CLEANUP STALE SESSIONS
  // ---------------------------------------------------------------------------

  Future<bool> _closeSessionDocument(
    CollectionReference<Map<String, dynamic>> collection,
    String sessionId,
  ) async {
    try {
      await collection.doc(sessionId).update({
        'isActive': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      debugPrint('LiveSharing could not close a failed start session: $e');
      return false;
    }
  }

  /// Marks any previously active sessions as inactive.
  ///
  /// Should be called once at app startup to handle sessions that were
  /// left active due to app crashes or force-closes.
  Future<void> cleanupStaleSessions() async {
    final collection = _sessionsCollection();
    if (collection == null) return;

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final prefs = await SharedPreferences.getInstance();
      final sessionId = prefs.getString(_sessionPreferenceKey(user.uid));
      if (sessionId == null) return;
      await collection.doc(sessionId).update({
        'isActive': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await prefs.remove(_sessionPreferenceKey(user.uid));
      debugPrint('LiveSharing closed a prior device session.');
    } catch (e) {
      debugPrint('LiveSharing → Cleanup error: $e');
      final user = FirebaseAuth.instance.currentUser;
      final prefs = await SharedPreferences.getInstance();
      final sessionId = user == null
          ? null
          : prefs.getString(_sessionPreferenceKey(user.uid));
      if (sessionId != null) {
        _snapshot = LiveSharingSnapshot(
          status: LiveSharingStatus.error,
          sessionId: sessionId,
          errorMessage:
              'A previous session could not be confirmed as ended. '
              'Retry stopping it when Firebase is available.',
        );
        notifyListeners();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // LOAD CONTACTS HELPER
  // ---------------------------------------------------------------------------

  /// Loads emergency contacts from SharedPreferences.
  ///
  /// Reuses the same storage key ("contacts") and [EmergencyContact] model
  /// used throughout the project.
  Future<List<EmergencyContact>> loadContacts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList('contacts') ?? [];

      return rawList.map((raw) {
        try {
          return EmergencyContact.fromJson(raw);
        } catch (_) {
          return EmergencyContact(name: 'Contact', phone: raw);
        }
      }).toList();
    } catch (e) {
      debugPrint('LiveSharing → Load contacts error: $e');
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // SNAPSHOT UPDATE HELPER
  // ---------------------------------------------------------------------------

  void _updateSnapshot({
    LiveSharingStatus? status,
    String? errorMessage,
    List<EmergencyContact>? selectedContacts,
  }) {
    _snapshot = LiveSharingSnapshot(
      status: status ?? _snapshot.status,
      sessionId: _snapshot.sessionId,
      startedAt: _snapshot.startedAt,
      lastUpdatedAt: _snapshot.lastUpdatedAt,
      latitude: _snapshot.latitude,
      longitude: _snapshot.longitude,
      address: _snapshot.address,
      speedKmh: _snapshot.speedKmh,
      selectedContacts: selectedContacts ?? _snapshot.selectedContacts,
      errorMessage: errorMessage,
    );

    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // DISPOSE
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    super.dispose();
  }
}
