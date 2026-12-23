class Station {
  const Station({
    required this.id,
    required this.name,
    this.latitude,
    this.longitude,
    this.altitudeM,
    this.lastSyncedAt,
  });

  final String id;
  final String name;
  final double? latitude;
  final double? longitude;
  final double? altitudeM;
  final DateTime? lastSyncedAt;

  factory Station.fromJson(Map<String, dynamic> json) => Station(
        id: (json['stationId'] ?? '').toString(),
        name: (json['stationName'] ?? json['stationId'] ?? 'محطة دون اسم').toString(),
        latitude: _asDouble(json['latitude']),
        longitude: _asDouble(json['longitude']),
        altitudeM: _asDouble(json['altitudeM']),
        lastSyncedAt: DateTime.tryParse((json['lastSyncedAt'] ?? '').toString()),
      );
}

class Reading {
  const Reading({
    required this.recordedAt,
    required this.group,
    required this.measurements,
    this.fetchedAt,
  });

  final DateTime recordedAt;
  final String group;
  final Map<String, dynamic> measurements;
  final DateTime? fetchedAt;

  factory Reading.fromJson(Map<String, dynamic> json) => Reading(
        recordedAt: DateTime.tryParse((json['recordedAt'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        group: (json['group'] ?? '').toString(),
        measurements: json['measurements'] is Map
            ? Map<String, dynamic>.from(json['measurements'] as Map)
            : const {},
        fetchedAt: DateTime.tryParse((json['fetchedAt'] ?? '').toString()),
      );
}

/// Returns actual sensor entries, unwrapping the stored `values` envelope.
/// Older records containing a direct sensor map remain supported.
Map<String, dynamic> sensorMeasurements(Reading reading) {
  final nested = reading.measurements['values'];
  if (nested is Map) {
    return Map<String, dynamic>.from(nested);
  }
  return reading.measurements;
}

double? _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}
