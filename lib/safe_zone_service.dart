import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'safe_zone_model.dart';

/// Singleton service that manages Safe Zone CRUD operations in Firestore.
///
/// Firestore structure:
/// ```
/// users/{userId}/safe_zones/{zoneId}
/// ```
///
/// Provides methods to create, read, update, delete, enable, and disable
/// safe zones. Handles unauthenticated users and Firestore errors gracefully.
class SafeZoneService extends ChangeNotifier {
  // ---------------------------------------------------------------------------
  // SINGLETON
  // ---------------------------------------------------------------------------

  static final SafeZoneService instance = SafeZoneService._internal();

  SafeZoneService._internal();

  // ---------------------------------------------------------------------------
  // STATE
  // ---------------------------------------------------------------------------

  /// Cached list of safe zones for the current user.
  List<SafeZone> _zones = [];

  /// Whether zones are currently being loaded from Firestore.
  bool _isLoading = false;

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  List<SafeZone> get zones => List.unmodifiable(_zones);

  /// Returns only enabled safe zones.
  List<SafeZone> get enabledZones =>
      _zones.where((z) => z.isEnabled).toList();

  bool get isLoading => _isLoading;

  int get zoneCount => _zones.length;

  // ---------------------------------------------------------------------------
  // FIRESTORE REFERENCE
  // ---------------------------------------------------------------------------

  /// Returns the Firestore collection reference for the current user's
  /// safe zones. Returns null if the user is not authenticated.
  CollectionReference<Map<String, dynamic>>? _zonesCollection() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('safe_zones');
  }

  String _localKey(String uid) => 'safe_zones_cache_$uid';

  Future<void> _cacheZones(String uid, List<SafeZone> zones) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _localKey(uid),
        jsonEncode(zones.map((zone) => zone.toLocalMap()).toList()),
      );
    } catch (error) {
      debugPrint('SafeZoneService cache write error: $error');
    }
  }

  Future<List<SafeZone>> _readCachedZones(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_localKey(uid));
      if (text == null) return [];
      final decoded = jsonDecode(text);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((row) => SafeZone.fromLocalMap(Map<String, dynamic>.from(row)))
          .where((zone) => zone.userId == uid)
          .toList();
    } catch (error) {
      debugPrint('SafeZoneService cache read error: $error');
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // CREATE
  // ---------------------------------------------------------------------------

  /// Creates a new safe zone in Firestore.
  ///
  /// Returns the created [SafeZone] with its Firestore-assigned ID,
  /// or null if the operation fails.
  Future<SafeZone?> createSafeZone({
    required String name,
    required double latitude,
    required double longitude,
    double radiusInMeters = 300.0,
    bool isEnabled = true,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180 ||
        !_isValidRadius(radiusInMeters)) {
      debugPrint('SafeZoneService → Invalid Safe Zone data.');
      return null;
    }

    final collection = _zonesCollection();
    if (collection == null) {
      debugPrint('SafeZoneService → Skipped create (no authenticated user).');
      return null;
    }

    final user = FirebaseAuth.instance.currentUser!;
    final now = DateTime.now();

    final zone = SafeZone(
      userId: user.uid,
      name: trimmedName,
      latitude: latitude,
      longitude: longitude,
      radiusInMeters: radiusInMeters,
      isEnabled: isEnabled,
      createdAt: now,
      updatedAt: now,
    );

    try {
      final docRef = await collection.add(zone.toFirestoreMap());

      final createdZone = zone.copyWith(id: docRef.id);

      _zones.insert(0, createdZone);
      notifyListeners();

      debugPrint(
        'SafeZoneService → Created: "${zone.name}" '
        '(${zone.latitude}, ${zone.longitude}, ${zone.radiusInMeters}m)',
      );

      return createdZone;
    } catch (e) {
      debugPrint('SafeZoneService → Create error: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // READ
  // ---------------------------------------------------------------------------

  /// Fetches all safe zones for the current user from Firestore.
  Future<List<SafeZone>> getSafeZones() async {
    final collection = _zonesCollection();
    if (collection == null) {
      _zones = [];
      notifyListeners();
      return [];
    }

    _isLoading = true;
    notifyListeners();

    try {
      final querySnapshot = await collection
          .orderBy('createdAt', descending: true)
          .get();

      _zones = querySnapshot.docs
          .map((doc) => SafeZone.fromFirestore(doc))
          .toList();
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) await _cacheZones(uid, _zones);

      debugPrint(
        'SafeZoneService → Loaded ${_zones.length} safe zones.',
      );
    } catch (e) {
      debugPrint('SafeZoneService → Read error: $e');
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) _zones = await _readCachedZones(uid);
    }

    _isLoading = false;
    notifyListeners();

    return _zones;
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  /// Updates an existing safe zone in Firestore.
  Future<bool> updateSafeZone({
    required String zoneId,
    String? name,
    double? latitude,
    double? longitude,
    double? radiusInMeters,
    bool? isEnabled,
  }) async {
    final collection = _zonesCollection();
    if (collection == null) return false;

    final Map<String, dynamic> updates = {
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (name != null && name.trim().isEmpty) return false;
    if (latitude != null && (!latitude.isFinite || latitude < -90 || latitude > 90)) return false;
    if (longitude != null && (!longitude.isFinite || longitude < -180 || longitude > 180)) return false;
    if (radiusInMeters != null && !_isValidRadius(radiusInMeters)) return false;

    if (name != null) updates['name'] = name.trim();
    if (latitude != null) updates['latitude'] = latitude;
    if (longitude != null) updates['longitude'] = longitude;
    if (radiusInMeters != null) updates['radiusInMeters'] = radiusInMeters;
    if (isEnabled != null) updates['isEnabled'] = isEnabled;

    try {
      await collection.doc(zoneId).update(updates);

      // Update local cache.
      final index = _zones.indexWhere((z) => z.id == zoneId);
      if (index != -1) {
        _zones[index] = _zones[index].copyWith(
          name: name,
          latitude: latitude,
          longitude: longitude,
          radiusInMeters: radiusInMeters,
          isEnabled: isEnabled,
          updatedAt: DateTime.now(),
        );
      }

      notifyListeners();

      debugPrint('SafeZoneService → Updated zone: $zoneId');
      return true;
    } catch (e) {
      debugPrint('SafeZoneService → Update error: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // DELETE
  // ---------------------------------------------------------------------------

  /// Deletes a safe zone from Firestore.
  Future<bool> deleteSafeZone(String zoneId) async {
    final collection = _zonesCollection();
    if (collection == null) return false;

    try {
      await collection.doc(zoneId).delete();

      _zones.removeWhere((z) => z.id == zoneId);
      notifyListeners();

      debugPrint('SafeZoneService → Deleted zone: $zoneId');
      return true;
    } catch (e) {
      debugPrint('SafeZoneService → Delete error: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // ENABLE / DISABLE
  // ---------------------------------------------------------------------------

  /// Enables a safe zone.
  Future<bool> enableSafeZone(String zoneId) async {
    return updateSafeZone(zoneId: zoneId, isEnabled: true);
  }

  /// Disables a safe zone.
  Future<bool> disableSafeZone(String zoneId) async {
    return updateSafeZone(zoneId: zoneId, isEnabled: false);
  }

  bool _isValidRadius(double radius) =>
      radius.isFinite && radius >= 100 && radius <= 5000;
}
