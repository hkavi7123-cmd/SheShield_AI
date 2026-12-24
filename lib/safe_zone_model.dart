import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents a user-defined Safe Zone with GPS coordinates and radius.
///
/// Firestore structure:
/// ```
/// users/{userId}/safe_zones/{zoneId}
///   ├── name
///   ├── latitude
///   ├── longitude
///   ├── radiusInMeters
///   ├── isEnabled
///   ├── createdAt
///   └── updatedAt
/// ```
class SafeZone {
  final String? id;
  final String? userId;
  final String name;
  final double latitude;
  final double longitude;
  final double radiusInMeters;
  final bool isEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SafeZone({
    this.id,
    this.userId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.radiusInMeters,
    required this.isEnabled,
    required this.createdAt,
    required this.updatedAt,
  });

  // ---------------------------------------------------------------------------
  // COPY WITH
  // ---------------------------------------------------------------------------

  SafeZone copyWith({
    String? id,
    String? userId,
    String? name,
    double? latitude,
    double? longitude,
    double? radiusInMeters,
    bool? isEnabled,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SafeZone(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusInMeters: radiusInMeters ?? this.radiusInMeters,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // FIRESTORE SERIALIZATION
  // ---------------------------------------------------------------------------

  /// Converts this Safe Zone to a Firestore-compatible map.
  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      'radiusInMeters': radiusInMeters,
      'isEnabled': isEnabled,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toLocalMap() => {
        'id': id,
        'userId': userId,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'radiusInMeters': radiusInMeters,
        'isEnabled': isEnabled,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory SafeZone.fromLocalMap(Map<String, dynamic> data) => SafeZone(
        id: data['id']?.toString(),
        userId: data['userId']?.toString(),
        name: data['name']?.toString() ?? 'Safe Zone',
        latitude: (data['latitude'] as num?)?.toDouble() ?? 0,
        longitude: (data['longitude'] as num?)?.toDouble() ?? 0,
        radiusInMeters: (data['radiusInMeters'] as num?)?.toDouble() ?? 300,
        isEnabled: data['isEnabled'] as bool? ?? true,
        createdAt: DateTime.tryParse(data['createdAt']?.toString() ?? '') ??
            DateTime.now(),
        updatedAt: DateTime.tryParse(data['updatedAt']?.toString() ?? '') ??
            DateTime.now(),
      );

  // ---------------------------------------------------------------------------
  // FIRESTORE DESERIALIZATION
  // ---------------------------------------------------------------------------

  /// Creates a [SafeZone] from a Firestore document snapshot.
  factory SafeZone.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};

    // Parse timestamps safely.
    DateTime parsedCreatedAt = DateTime.now();
    final dynamic createdTs = data['createdAt'];
    if (createdTs is Timestamp) {
      parsedCreatedAt = createdTs.toDate();
    }

    DateTime parsedUpdatedAt = DateTime.now();
    final dynamic updatedTs = data['updatedAt'];
    if (updatedTs is Timestamp) {
      parsedUpdatedAt = updatedTs.toDate();
    }

    final latitude = (data['latitude'] as num?)?.toDouble();
    final longitude = (data['longitude'] as num?)?.toDouble();
    final radius = (data['radiusInMeters'] as num?)?.toDouble();

    return SafeZone(
      id: doc.id,
      userId: data['userId']?.toString(),
      name: data['name']?.toString().trim().isNotEmpty == true
          ? data['name'].toString().trim()
          : 'Safe Zone',
      latitude: latitude != null && latitude.isFinite ? latitude : 0.0,
      longitude: longitude != null && longitude.isFinite ? longitude : 0.0,
      radiusInMeters:
          radius != null && radius.isFinite && radius > 0 ? radius : 300.0,
      isEnabled: data['isEnabled'] is bool ? data['isEnabled'] as bool : true,
      createdAt: parsedCreatedAt,
      updatedAt: parsedUpdatedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // DISPLAY HELPERS
  // ---------------------------------------------------------------------------

  /// Returns a human-readable radius label.
  String get radiusLabel {
    if (radiusInMeters >= 1000) {
      return '${(radiusInMeters / 1000).toStringAsFixed(1)} km';
    }
    return '${radiusInMeters.toInt()} m';
  }

  /// Returns an icon-suitable emoji based on the zone name.
  String get emoji {
    final lower = name.toLowerCase();
    if (lower.contains('home')) return '🏠';
    if (lower.contains('college') || lower.contains('school') || lower.contains('university')) return '🎓';
    if (lower.contains('work') || lower.contains('office')) return '🏢';
    if (lower.contains('hostel') || lower.contains('dorm')) return '🏨';
    if (lower.contains('gym') || lower.contains('fitness')) return '💪';
    if (lower.contains('hospital') || lower.contains('clinic')) return '🏥';
    return '📍';
  }
}

/// Allowed radius values (in meters) for user selection.
const List<double> safeZoneRadiusOptions = [
  100,
  250,
  300,
  500,
  1000,
];
