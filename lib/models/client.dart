class Client {
  const Client({
    required this.id,
    required this.name,
    required this.createdAt,
    this.lat,
    this.lng,
    this.isSynced = false,
  });

  final String id;
  final String name;
  final double? lat;
  final double? lng;
  final DateTime createdAt;
  final bool isSynced;

  bool get hasLocation => lat != null && lng != null;

  Client copyWith({
    String? id,
    String? name,
    double? lat,
    double? lng,
    DateTime? createdAt,
    bool? isSynced,
  }) {
    return Client(
      id: id ?? this.id,
      name: name ?? this.name,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      createdAt: createdAt ?? this.createdAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'lat': lat,
      'lng': lng,
      'created_at': createdAt.toIso8601String(),
      'is_synced': isSynced ? 1 : 0,
    };
  }

  /// Payload sent to Supabase. The local-only `is_synced` flag is removed.
  Map<String, Object?> toRemoteMap() {
    return {
      'id': id,
      'name': name,
      'lat': lat,
      'lng': lng,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Client.fromMap(Map<String, dynamic> map) {
    return Client(
      id: map['id'] as String,
      name: map['name'] as String,
      lat: (map['lat'] as num?)?.toDouble(),
      lng: (map['lng'] as num?)?.toDouble(),
      createdAt: DateTime.parse(map['created_at'] as String),
      isSynced: ((map['is_synced'] as num?)?.toInt() ?? 0) == 1,
    );
  }
}
